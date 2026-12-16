module v3d

import math

pub struct Panel {
pub:
	center Vec3
	width  f32
	height f32
	right  Vec3 = Vec3{1, 0, 0}
	up     Vec3 = Vec3{0, 1, 0}
}

pub struct Blend {
pub:
	tint         Color = Color{1, 1, 1}
	opacity      f32   = 1
	additive     bool
	ignore_depth bool
}

// draw_panel composites a textured rectangle before finish. Draw translucent
// panels back to front. Opaque depth is tested but never changed.
pub fn (mut f Frame) draw_panel(tex &Texture, panel Panel, blend Blend) {
	if f.collect_stats { f.stats.draw_calls++ }
	if panel.width <= 0 || panel.height <= 0 || f.width == 0 { return }
	right := panel.right.scale(panel.width * 0.5)
	up := panel.up.scale(panel.height * 0.5)
	minus, plus := panel.center - right, panel.center + right
	f.panel_view(tex, [f.view.transform(minus + up), f.view.transform(plus + up),
		f.view.transform(plus - up), f.view.transform(minus - up)]!, blend)
}

// draw_sprite uses a screen-space center and pixel size. Tilt rotates the
// sprite around its horizontal center line in radians.
pub fn (mut f Frame) draw_sprite(tex &Texture, x f32, y f32, width f32, height f32, tilt f32, blend Blend) {
	if f.collect_stats { f.stats.draw_calls++ }
	if width <= 0 || height <= 0 || f.width == 0 { return }
	view := f.view
	center := vec3(x - view.center_x, view.center_y - y, view.focal)
	right := vec3(width * 0.5, 0, 0)
	up := vec3(0, math.cosf(tilt), -math.sinf(tilt)).scale(height * 0.5)
	if view.orthographic {
		mid := vec3(center.x / view.focal, center.y / view.focal, view.near + (view.far-view.near)*0.5)
		h, v := right.scale(1/view.focal), vec3(0,up.y/view.focal,0)
		f.panel_view(tex, [mid-h+v,mid+h+v,mid+h-v,mid-h-v]!, Blend{...blend,ignore_depth:true})
		return
	}
	// Keep the anchor fixed during rotation, including off-axis captions.
	shear := vec3(center.x, center.y, 0).scale(up.z / view.focal)
	v := up + shear
	scale := (view.near + (view.far - view.near) * 0.5) / view.focal
	f.panel_view(tex, [(center - right + v).scale(scale), (center + right + v).scale(scale),
		(center + right - v).scale(scale), (center - right - v).scale(scale)]!, Blend{ ...blend, ignore_depth: true })
}

// A clipped quad is convex. Interpolate (u/z,v/z,1/z) along its two
// intersections with each scanline so no shared diagonal is blended twice.
fn (mut f Frame) panel_view(tex &Texture, corners [4]Vec3, blend Blend) {
	opacity := math.min(f32(1), positive(blend.opacity))
	if tex.rgb.len == 0 || opacity == 0 { return }
	mut poly := [clipped_capacity]ClipVertex{}
	for i, p in corners {
		if !p.finite() { return }
		poly[i] = ClipVertex{Vertex{
			u: if i in [1, 2] { 1 } else { 0 }
			v: if i >= 2 {
				1
			} else {
				0
			}
		}, p}
	}
	mut n := 4
	for plane in f.planes {
		n = clip_polygon(mut poly, n, plane)
		if n < 3 { return }
	}
	mut points := [clipped_capacity]Projection{}
	mut attrs := [clipped_capacity]Vec3{}
	mut top, mut bottom := f32(f.height), f32(0)
	for i in 0 .. n {
		p := f.view.screen(poly[i].view) or { return }
		points[i] = p
		top = math.min(top, p.y)
		bottom = math.max(bottom, p.y)
		v := poly[i].vertex
		attrs[i] = if f.view.orthographic { vec3(v.u*tex.width,v.v*tex.height,p.depth) } else {
			vec3(v.u * tex.width, v.v * tex.height, 1).scale(1 / p.depth)
		}
	}
	for y in span_start(top, f.height) .. span_start(bottom, f.height) {
		py := f32(y) + 0.5
		mut left, mut right := f32(f.width), f32(0)
		mut a, mut b := Vec3{}, Vec3{}
		mut j := n - 1
		for i in 0 .. n {
			p, q := points[j], points[i]
			if (p.y <= py) != (q.y <= py) {
				t := (py - p.y) / (q.y - p.y)
				x := p.x + t * (q.x - p.x)
				attr := attrs[j].lerp(attrs[i], t)
				if x < left { left, a = x, attr }
				if x > right { right, b = x, attr }
			}
			j = i
		}
		if right <= left { continue }
		step := (b - a).scale(1 / (right - left))
		for x in span_start(left, f.width) .. span_start(right, f.width) {
			at := y * f.width + x
			uv := a + step.scale(f32(x) + 0.5 - left)
			if uv.z <= 0 { continue }
			factor := if f.view.orthographic { f32(1) } else { 1 / uv.z }
			depth := if f.view.orthographic { uv.z } else { factor }
			if !blend.ignore_depth && depth > f.depths[at] { continue }
			color, alpha := tex.filtered(uv.x * factor - 0.5, uv.y * factor - 0.5)
			keep := if blend.additive { f32(1) } else { 1 - alpha * opacity }
			f.colors[at] = f.colors[at].scale(keep) + color.multiply(blend.tint).scale(opacity)
		}
	}
}

@[inline]
fn span_start(edge f32, limit int) int {
	return int(math.clamp(math.ceil(edge - 0.5), 0, limit))
}

// Clamp at the panel edge and premultiply before filtering transparent texels.
@[inline]
fn (t &Texture) filtered(x f32, y f32) (Color, f32) {
	s := f32(math.clamp(x, 0, f32(t.width - 1)))
	r := f32(math.clamp(y, 0, f32(t.height - 1)))
	u, v := int(s), int(r)
	dx, dy := s - u, r - v
	i := v * t.width + u
	j := if u + 1 < t.width { i + 1 } else { i }
	stride := if v + 1 < t.height { t.width } else { 0 }
	mut sum := Color{}
	mut alpha := f32(0)
	for k, p in [i, j, i + stride, j + stride]! {
		weight := f32((if k & 1 == 0 { 1 - dx } else { dx }) * (if k < 2 { 1 - dy } else { dy }))
		a := if t.alpha.len > 0 { f32(weight * t.alpha[p] / 255) } else { weight }
		alpha += a
		q := 3 * p
		if t.space == .srgb {
			sum = sum + t.texel(p % t.width, p / t.width).scale(a * 255)
		} else {
			sum = sum + color(t.rgb[q], t.rgb[q + 1], t.rgb[q + 2]).scale(a)
		}
	}
	return sum.scale(1.0 / 255), alpha
}
