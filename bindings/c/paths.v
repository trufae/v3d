module v3d_c

import math
import v3d

@[export: 'v3d_spline_new']
fn spline_new(data &v3d.Waypoint, count uint) &v3d.Spline {
	if isnil(data) || count < 2 || count > uint(max_i32) / sizeof(v3d.Waypoint) {
		fail(.invalid_argument, 'invalid spline input')
		return unsafe { nil }
	}
	points := []v3d.Waypoint{len: int(count), init: unsafe { data[index] }}
	path := v3d.spline(points) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	handle := &v3d.Spline{...path}
	mut ctx := current_context()
	ctx.splines[uint(handle)] = handle
	return handle
}

@[export: 'v3d_spline_sample']
fn spline_sample(path &v3d.Spline, time f32, mut out v3d.Vec3) bool {
	if !owns_spline(path) { return false }
	if isnil(&out) || !math.is_finite(time) { return fail(.invalid_argument, 'invalid path sample') }
	out = path.sample(time)
	return true
}

@[export: 'v3d_spline_free']
fn spline_free(path &v3d.Spline) {
	if isnil(path) || !owns_spline(path) { return }
	mut ctx := current_context()
	ctx.splines.delete(uint(path))
}

@[export: 'v3d_polyline_new']
fn polyline_new(data &v3d.Vec3, count uint) &v3d.Polyline {
	if isnil(data) || count < 2 || count > uint(max_i32) / sizeof(v3d.Vec3) {
		fail(.invalid_argument, 'invalid polyline input')
		return unsafe { nil }
	}
	points := []v3d.Vec3{len: int(count), init: unsafe { data[index] }}
	path := v3d.polyline(points) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	handle := &v3d.Polyline{...path}
	mut ctx := current_context()
	ctx.polylines[uint(handle)] = handle
	return handle
}

@[export: 'v3d_polyline_sample']
fn polyline_sample(path &v3d.Polyline, fraction f32, mut out v3d.Vec3) bool {
	if !owns_polyline(path) { return false }
	if isnil(&out) || !math.is_finite(fraction) { return fail(.invalid_argument, 'invalid path sample') }
	out = path.sample(fraction)
	return true
}

@[export: 'v3d_polyline_free']
fn polyline_free(path &v3d.Polyline) {
	if isnil(path) || !owns_polyline(path) { return }
	mut ctx := current_context()
	ctx.polylines.delete(uint(path))
}

@[export: 'v3d_polyline_length']
fn polyline_length(path &v3d.Polyline) f32 {
	if !owns_polyline(path) { return 0 }
	return path.length
}

@[export: 'v3d_frame_draw_polyline']
fn draw_polyline(mut f v3d.Frame, path &v3d.Polyline, fraction f32, width f32, color v3d.Color, id u32, additive bool) bool {
	if !owns_frame(f) || !owns_polyline(path) { return false }
	if !math.is_finite(fraction) || !math.is_finite(width) || width <= 0 || !finite_color(color) {
		return fail(.invalid_argument, 'invalid polyline stroke')
	}
	f.draw_polyline(path, fraction, width, v3d.Stroke{color: color, object_id: id, additive: additive})
	return true
}
