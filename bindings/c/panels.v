module v3d_c

import math
import v3d

struct CRect {
	x i32
	y i32
	width i32
	height i32
}

fn finite_color(c v3d.Color) bool {
	return math.is_finite(c.r) && math.is_finite(c.g) && math.is_finite(c.b)
}

@[export: 'v3d_blend_default']
fn blend_default() v3d.Blend {
	return v3d.Blend{}
}

fn blend_options(b &v3d.Blend) !v3d.Blend {
	if isnil(b) { return v3d.Blend{} }
	if !finite_color(b.tint) || !math.is_finite(b.opacity) || b.opacity < 0 || b.opacity > 1 {
		return error('expected finite tint and opacity in [0,1]')
	}
	return *b
}

@[export: 'v3d_frame_draw_panel']
fn draw_panel(mut f v3d.Frame, t &v3d.Texture, p &v3d.Panel, b &v3d.Blend) bool {
	if !owns_frame(f) || !owns_texture(t) { return false }
	if isnil(p) || !finite_vec(p.center) || !finite_vec(p.right) || !finite_vec(p.up)
		|| !math.is_finite(p.width) || !math.is_finite(p.height) || p.width <= 0 || p.height <= 0
		|| p.right.cross(p.up).normalized() == (v3d.Vec3{}) {
		return fail(.invalid_argument, 'invalid panel size or axes')
	}
	blend := blend_options(b) or { return fail(.invalid_argument, err.msg()) }
	f.draw_panel(t, *p, blend)
	return true
}

@[export: 'v3d_frame_draw_sprite']
fn draw_sprite(mut f v3d.Frame, t &v3d.Texture, x f32, y f32, w f32, h f32, tilt f32, b &v3d.Blend) bool {
	if !owns_frame(f) || !owns_texture(t) { return false }
	if !math.is_finite(x) || !math.is_finite(y) || !math.is_finite(tilt)
		|| !math.is_finite(w) || !math.is_finite(h) || w <= 0 || h <= 0 {
		return fail(.invalid_argument, 'invalid sprite')
	}
	blend := blend_options(b) or { return fail(.invalid_argument, err.msg()) }
	f.draw_sprite(t, x, y, w, h, tilt, blend)
	return true
}

@[export: 'v3d_frame_overlay']
fn overlay(mut f v3d.Frame, t &v3d.Texture, r CRect, flip_x bool, tint v3d.Color) bool {
	if !owns_frame(f) || !owns_texture(t) { return false }
	if r.width <= 0 || r.height <= 0 || !finite_color(tint) {
		return fail(.invalid_argument, 'invalid overlay rectangle or tint')
	}
	f.overlay(t, v3d.PixelRect{r.x, r.y, r.width, r.height}, flip_x: flip_x, tint: tint)
	return true
}
