module v3d

import math

pub struct Ray {
pub:
	origin    Vec3
	direction Vec3
}

struct RayScene {
mut:
	objects      []RayMesh
	lights       []Light
	shadows_ready bool
	reflections_ready bool
	reflections  RayTree
	shadows      RayTree
	shadow_roots [][2]int
}

struct RayMesh {
	bounds      Aabb
	triangles   []Triangle
	source      Mesh
	pose        Pose
	material    Material
	id          u32
	shadow_only bool
}

fn (m &RayMesh) cutout(t &Triangle, weights Vec3) bool {
	if m.material.alpha_test <= 0 && !m.material.blended() {
		return false
	}
	u := t.a.u * weights.x + t.b.u * weights.y + t.c.u * weights.z
	v := t.a.v * weights.x + t.b.v * weights.y + t.c.v * weights.z
	return m.material.cutout_at(&m.material.texture, u, v) || (m.material.blended() && m.material.coverage(&m.material.texture, u, v) <= 0)
}

struct RayHit {
	object   int
	index    int
	weights  Vec3
	distance f32
}

fn ray_mesh(obj &Object, options RenderOptions, shadow_only bool) RayMesh {
	local := obj.mesh.bounds() or { return RayMesh{} }
	pose := obj.pose()
	bounds := pose.bounds(local)
	if !bounds.min.finite() || !bounds.max.finite() { return RayMesh{} }
	triangles := []Triangle{len: obj.mesh.triangle_count(), init: pose.triangle(obj.mesh.triangle(index))}
	return RayMesh{
		bounds: bounds
		triangles: triangles
		pose: pose
		material: options.material(obj.material)
		id: obj.id
		shadow_only: shadow_only
	}
}

fn (m &Mesh) same_geometry(other &Mesh) bool {
	return m.vertices.data == other.vertices.data && m.indices.data == other.indices.data
		&& m.triangles == other.triangles
}

// A frame retains one slot per object in the previous draw. Compare public
// triangle data against a snapshot, since a caller can reuse its backing array.
// Indexed buffers are private and immutable.
fn (mut s RayScene) update(scene &Scene, options RenderOptions, lights []Light) {
	count := scene.objects.len + if options.shadows { scene.shadow_objects.len } else { 0 }
	if count != s.objects.len {
		s.reflections_ready = false
		s.shadows_ready = false
		if count < s.objects.len {
			s.objects.trim(count)
		}
	}
	for i in 0 .. count {
		shadow_only := i >= scene.objects.len
		obj := if shadow_only { &scene.shadow_objects[i - scene.objects.len] } else { &scene.objects[i] }
		if i < s.objects.len {
			old := &s.objects[i]
			if old.shadow_only != shadow_only { s.reflections_ready = false }
			if old.pose == obj.pose() && old.source.same_geometry(&obj.mesh) && old.triangles.len > 0 {
				if old.material.no_shadow != obj.material.no_shadow { s.shadows_ready = false }
				s.objects[i] = RayMesh{
					...old
					material: options.material(obj.material)
					id: obj.id
					shadow_only: shadow_only
				}
				continue
			}
		}
		s.shadows_ready = false
		if !shadow_only { s.reflections_ready = false }
		fresh := ray_mesh(obj, options, shadow_only)
		slot := RayMesh{
			...fresh
			source: Mesh{ ...obj.mesh, triangles: obj.mesh.triangles.clone() }
		}
		if i == s.objects.len {
			s.objects << slot
		} else {
			s.objects[i] = slot
		}
	}
	if !s.reflections_ready && options.reflections && scene.has_scene_reflection() {
		s.prepare_reflections()
	}
	if options.shadows && (!s.shadows_ready || !same_light_ranges(s.lights, lights)) {
		s.prepare_shadows(lights)
		s.lights = lights.clone()
		s.shadows_ready = true
	}
}

fn (c &RenderContext) light_blocked(index int, light Light, point Vec3) bool {
	mut direction := light.direction
	mut distance := c.far
	if light.kind != .directional {
		offset := light.position - point
		distance = offset.length()
		direction = offset.scale(1 / distance)
	}
	bias := f32(0.0004)
	return c.ray_scene.occluded(index, Ray{point + direction.scale(bias), direction}, distance - bias)
}

fn (mut s RayScene) prepare_reflections() {
	s.reflections.items.clear()
	s.reflections.nodes.clear()
	for i, obj in s.objects {
		if obj.shadow_only { continue }
		for j, t in obj.triangles {
			s.reflections.items << RayItem{triangle_bounds(&t), j, i}
		}
	}
	if s.reflections.items.len > 0 {
		s.reflections.build(0, s.reflections.items.len, 0)
	}
	s.reflections_ready = true
}

// Keep one-off scene queries linear so they never pay for building a tree.
fn (s &RayScene) trace_linear(ray Ray, max_distance f32) ?RayHit {
	mut closest := max_distance
	mut hit := ?RayHit(none)
	segment := ray.segment()
	for object_index, obj in s.objects {
		if obj.shadow_only || !segment.crosses(obj.bounds, closest) { continue }
		for i, t in obj.triangles {
			weights, distance := ray.intersect(t, closest) or { continue }
			if obj.cutout(t, weights) { continue }
			closest = distance
			hit = RayHit{object_index, i, weights, distance}
		}
	}
	return hit
}

// Traversal order differs from draw order. Resolve equal distances by the
// original object and triangle indices, just as a linear scan does.
@[direct_array_access]
fn (s &RayScene) trace(ray Ray, max_distance f32) ?RayHit {
	segment := ray.segment()
	mut best := RayHit{object: -1, distance: max_distance}
	mut i := 0
	for i < s.reflections.nodes.len {
		node := &s.reflections.nodes[i]
		// The f32 triangle test can round a shared vertex a few ulps nearer
		// than the f64 slab test. Only prune beyond that rounding margin.
		if !segment.crosses(node.bounds, best.distance * f32(1.000002)) {
			i = node.next
			continue
		}
		for j in node.start .. node.end {
			item := &s.reflections.items[j]
			obj := &s.objects[item.object]
			t := &obj.triangles[item.triangle]
			weights, distance := ray.intersect(t, max_distance) or { continue }
			if distance > best.distance { continue }
			if distance == best.distance && (item.object > best.object
				|| (item.object == best.object && item.triangle >= best.index)) { continue }
			if obj.cutout(t, weights) { continue }
			best = RayHit{item.object, item.triangle, weights, distance}
		}
		i++
	}
	if best.object < 0 { return none }
	return best
}

@[inline]
fn (r Ray) intersect(t &Triangle, limit f32) ?(Vec3, f32) {
	ab, ac := t.b.position - t.a.position, t.c.position - t.a.position
	p := r.direction.cross(ac)
	det := ab.dot(p)
	if det == 0 || !math.is_finite(det) {
		return none
	}
	offset := r.origin - t.a.position
	u := offset.dot(p) / det
	if u < 0 || u > 1 {
		return none
	}
	q := offset.cross(ab)
	v := r.direction.dot(q) / det
	if v < 0 || u + v > 1 {
		return none
	}
	distance := ac.dot(q) / det
	if distance > min_ray_distance && distance < limit {
		return vec3(1 - u - v, u, v), distance
	}
	return none
}

pub struct RaycastHit {
pub:
	object_id u32
	triangle_index u32
	distance f32
	position Vec3
	normal Vec3
	u f32
	v f32
}

// raycast queries visible geometry, including off-screen meshes, in world units.
// Alpha cutouts are skipped. The range is exclusive at both ends.
pub fn (s &Scene) raycast(ray Ray, max_distance f32) ?RaycastHit {
	if s.parents.len > 0 {
		resolved := s.world_scene() or { return none }
		return resolved.raycast(ray,max_distance)
	}
	dir := ray.direction.normalized()
	if !ray.origin.finite() || dir == (Vec3{}) || !math.is_finite(max_distance)
		|| max_distance <= min_ray_distance { return none }
	rays := RayScene{ objects: s.objects.map(ray_mesh(&it, RenderOptions{}, false)) }
	hit := rays.trace_linear(Ray{ray.origin, dir}, max_distance) or { return none }
	obj := &rays.objects[hit.object]
	t := obj.triangles[hit.index]
	f := fragment_at(t.a, t.b, t.c, hit.weights, hit.distance, obj.id)
	return RaycastHit{obj.id, u32(hit.index), hit.distance, f.position, f.normal, f.u, f.v}
}
