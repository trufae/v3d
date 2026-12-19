module v3d

import math

// Clipping a convex polygon against a plane can add at most one vertex.
const clipped_capacity = 3 + 6 + 1

struct ClipVertex {
	vertex Vertex
	view   Vec3
}

fn clip_polygon(mut vertices [clipped_capacity]ClipVertex, count int, plane Plane) int {
	mut distances := [clipped_capacity]f64{}
	mut inside := 0
	for i in 0 .. count {
		distances[i] = plane.distance(vertices[i].view)
		inside += int(distances[i] >= 0)
	}
	if inside == count {
		return count
	}
	if inside == 0 {
		return 0
	}
	mut output := [clipped_capacity]ClipVertex{}
	mut n := 0
	mut a := vertices[count - 1]
	mut da := distances[count - 1]
	for i in 0 .. count {
		b := vertices[i]
		db := distances[i]
		if (da < 0) != (db < 0) && da != 0 && db != 0 {
			av, bv := a.vertex, b.vertex
			t := f32(da / (da - db))
			output[n] = ClipVertex{
				view:   intersection(a.view, b.view, da, db)
				vertex: Vertex{av.position.lerp(bv.position, t), av.normal.lerp(bv.normal, t), av.u + (bv.u - av.u) * t, av.v + (bv.v - av.v) * t}
			}
			n++
		}
		if db >= 0 {
			output[n] = b
			n++
		}
		a, da = b, db
	}
	for i in 0 .. n {
		vertices[i] = output[i]
	}
	return n
}

pub fn (mut f Frame) draw_triangle(triangle Triangle, material Material, object_id u32) {
	if f.collect_stats { f.stats.draw_calls++ }
	context := RenderContext{ eye: f.view.eye, background: f.background, parallel: if f.view.orthographic { f.view.forward } else { Vec3{} } }
	surface := new_surface(material, object_id)
	f.draw_surface(triangle, &surface, &context)
}

fn (mut f Frame) draw_surface(t Triangle, surface &Surface, context &RenderContext) {
	if f.width == 0 {
		return
	}
	if f.collect_stats { f.stats.submitted_triangles++ }
	mut vertices := [clipped_capacity]ClipVertex{}
	for i, v in [t.a, t.b, t.c]! {
		view := f.view.transform(v.position)
		if !view.finite() {
			if f.collect_stats { f.stats.rejected_triangles++ }
			return
		}
		vertices[i] = ClipVertex{v, view}
	}
	mut count := 3
	mut clipped := false
	if plane := context.clip {
		if f.collect_stats {
			for i in 0 .. count {
				if plane.distance(vertices[i].view) < 0 { clipped = true }
			}
		}
		count = clip_polygon(mut vertices, count, plane)
		if count < 3 {
			if f.collect_stats { f.stats.rejected_triangles++ }
			return
		}
	}
	mut outside, mut common := u8(0), u8(0x3f)
	for i in 0 .. count {
		mask := f.frustum_outcode(vertices[i].view)
		outside |= mask
		common &= mask
	}
	if common != 0 {
		if f.collect_stats { f.stats.rejected_triangles++ }
		return
	}
	if outside != 0 {
		for plane in f.planes {
			count = clip_polygon(mut vertices, count, plane)
			if count < 3 {
				if f.collect_stats { f.stats.rejected_triangles++ }
				return
			}
		}
	}
	if f.collect_stats && (clipped || outside != 0) { f.stats.clipped_triangles++ }
	mut points := [clipped_capacity]ScreenVertex{}
	for i in 0 .. count {
		mut p := f.view.screen(vertices[i].view) or { return }
		$if v3d_fixed_edges ? || v3d_step_edges ? {
			p = snap_projection(p, f.width, f.height)
		}
		points[i] = ScreenVertex{vertices[i].vertex, p, if f.view.orthographic { f32(1) } else { 1.0 / p.depth }}
	}
	tangents := if context.depth_only {
		TangentFrame{}
	} else {
		t.bump_frame(&surface.material.bump)
	}
	for i in 1 .. count - 1 {
		f.raster_triangle(points[0], points[i], points[i + 1], surface, tangents, context)
	}
}

struct ScreenVertex {
	vertex Vertex
	point  Projection
	inv_z  f32
}

// Use the sample as a common origin. Products of two f32 deltas are exact in
// f64, so reversing a shared edge negates the result even with fused math.
@[inline]
fn edge(a Projection, b Projection, x f32, y f32) f32 {
	return f32(f64(x - a.x) * (b.y - y) - f64(y - a.y) * (b.x - x))
}

// Give a shared edge to exactly one blended face, independent of winding.
fn owns_edge(a Projection, b Projection, area f32) bool {
	return (a.y < b.y || (a.y == b.y && a.x < b.x)) == (area > 0)
}

fn (mut f Frame) raster_triangle(a ScreenVertex, b ScreenVertex, c ScreenVertex, surface &Surface, tangents TangentFrame, context &RenderContext) {
	pa, pb, pc := a.point, b.point, c.point
	area := $if v3d_fixed_edges ? || v3d_step_edges ? {
		f32(grid_edge(edge_point(pa), edge_point(pb), edge_point(pc))) * edge_unit
	} $else {
		edge(pa, pb, pc.x, pc.y)
	}
	if math.abs(area) < 1e-6 {
		return
	}
	// The reflected view reverses handedness. Test after near-plane clipping.
	if f.backface_culling && (area < 0) != (context.clip != none) { return }
	if f.collect_stats { f.stats.rasterized_triangles++ }
	left := math.max(0, int(math.floor(math.min(pa.x, math.min(pb.x, pc.x)))))
	right := math.min(f.width, int(math.ceil(math.max(pa.x, math.max(pb.x, pc.x)))))
	top := math.max(0, int(math.floor(math.min(pa.y, math.min(pb.y, pc.y)))))
	bottom := math.min(f.height, int(math.ceil(math.max(pa.y, math.max(pb.y, pc.y)))))
	if left >= right || top >= bottom { return }
	if f.tiles.enabled {
		f.queue_triangle(RasterJob{a, b, c, area, tangents, f.tiles.object, surface.triangle_index,
			left, right, top, bottom}, context)
		return
	}
	f.raster_region(a, b, c, area, surface, tangents, context, surface.triangle_index, left, right, top, bottom)
}

// Raster bounds are clipped to the frame, and each optional buffer is
// either empty or sized to the same pixel count as depths.
@[direct_array_access]
fn (mut f Frame) raster_region(a ScreenVertex, b ScreenVertex, c ScreenVertex, area f32, surface &Surface, tangents TangentFrame, context &RenderContext, triangle_index int, left int, right int, top int, bottom int) {
	pa, pb, pc := a.point, b.point, c.point
	inv_area := 1 / area
	blend := surface.material.blended()
	reflector := surface.material.reflection.mode == .planar && surface.reflection_strength > 0
	mut steps := EdgeSteps{}
	$if v3d_fixed_edges ? || v3d_step_edges ? {
		steps = edge_steps(pa, pb, pc, inv_area, left, top)
	}
	for y in top .. bottom {
		mut row := $if v3d_fixed_edges ? || v3d_step_edges ? {
			steps.row.advance(steps.dy)
		} $else { EdgeValues{} }
		for x in left .. right {
			mut wa, mut wb, mut wc := f32(0), f32(0), f32(0)
			$if v3d_fixed_edges ? || v3d_step_edges ? {
				sample := row.advance(steps.dx)
				if sample.a < 0 || sample.b < 0 || sample.c < 0 { continue }
				wa = f32(sample.a) * steps.scale
				wb = f32(sample.b) * steps.scale
				wc = f32(sample.c) * steps.scale
			} $else {
				px, py := f32(x) + 0.5, f32(y) + 0.5
				wa = edge(pb, pc, px, py) * inv_area
				wb = edge(pc, pa, px, py) * inv_area
				wc = edge(pa, pb, px, py) * inv_area
				if wa < 0 || wb < 0 || wc < 0 { continue }
			}
			if blend && ((wa == 0 && !owns_edge(pb, pc, area)) || (wb == 0 && !owns_edge(pc, pa, area))
				|| (wc == 0 && !owns_edge(pa, pb, area))) { continue }
			perspective := vec3(wa * a.inv_z, wb * b.inv_z, wc * c.inv_z)
			inv_sum := 1 / (perspective.x + perspective.y + perspective.z)
			depth := if f.view.orthographic {
				(wa * pa.depth + wb * pb.depth + wc * pc.depth) * inv_sum
			} else { (wa + wb + wc) * inv_sum }
			at := y * f.width + x
			if depth >= f.depths[at] || (context.visible_depths.len > 0
				&& depth > context.visible_depths[at]) {
				continue
			}
			weights := perspective.scale(inv_sum)
			base := &surface.material.texture
			level := if base.levels.len == 0 { 0 } else {
				base.raster_level(a,b,c,weights,inv_sum*inv_area)
			}
			tex := if level > 0 { &base.levels[level-1] } else { base }
			mut alpha := f32(1)
			if surface.material.alpha_test > 0 || blend {
				u := a.vertex.u * weights.x + b.vertex.u * weights.y + c.vertex.u * weights.z
				v := a.vertex.v * weights.x + b.vertex.v * weights.y + c.vertex.v * weights.z
				if surface.material.cutout_at(tex, u, v) { continue }
				if blend {
					alpha = surface.material.coverage(tex, u, v)
					if alpha <= 0 { continue }
				}
			}
			if context.depth_only {
				f.depths[at] = depth
				if f.mirror_mask.len > 0 {
					f.mirror_mask[at] = reflector && !context.fog.opaque_at(depth)
				}
				continue
			}
			// Fog hides the surface color, but coverage, depth and picking still matter.
			source := if context.fog.opaque_at(depth) {
				context.fog.color
			} else {
				if f.collect_stats { f.stats.shaded_pixels++ }
				fragment := fragment_at(a.vertex, b.vertex, c.vertex, weights, depth, surface.id)
				surface.shade(context, tex, fragment, tangents, at)
			}
			if blend {
				f.colors[at] = f.colors[at].mix(source, alpha)
				if !surface.material.blend_write_depth { continue }
			} else {
				f.colors[at] = source
			}
			f.depths[at] = depth
			f.ids[at] = surface.id
			if f.triangles.len > 0 { f.triangles[at] = triangle_index }
		}
	}
}

fn fragment_at(a Vertex, b Vertex, c Vertex, w Vec3, depth f32, id u32) Fragment {
	return Fragment{
		position:  a.position.scale(w.x) + b.position.scale(w.y) + c.position.scale(w.z)
		normal:    (a.normal.scale(w.x) + b.normal.scale(w.y) + c.normal.scale(w.z)).normalized()
		u:         a.u * w.x + b.u * w.y + c.u * w.z
		v:         a.v * w.x + b.v * w.y + c.v * w.z
		depth:     depth
		object_id: id
	}
}
