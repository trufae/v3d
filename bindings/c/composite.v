module v3d_c

import math
import v3d

@[export: 'v3d_frame_composite']
fn composite(mut f v3d.Frame, layer &v3d.Frame, b &v3d.Blend) bool {
	if !owns_frame(f) || !owns_frame(layer) { return false }
	blend := blend_options(b) or { return fail(.invalid_argument, err.msg()) }
	f.composite(layer, blend)
	return true
}

@[export: 'v3d_frame_highlights']
fn highlights(mut f v3d.Frame, source &v3d.Frame, threshold f32) bool {
	if !owns_frame(f) || !owns_frame(source) { return false }
	if !math.is_finite(threshold) || source.width < f.width || source.height < f.height {
		return fail(.invalid_argument, 'expected finite threshold and source at least as large as destination')
	}
	f.highlights(source, threshold)
	return true
}

@[export: 'v3d_frame_soften']
fn soften(mut f v3d.Frame, radius i32) bool {
	if !owns_frame(f) { return false }
	if radius < 0 {
		return fail(.invalid_argument, 'invalid soften parameters')
	}
	f.soften(radius)
	return true
}

@[export: 'v3d_frame_depth_blur']
fn depth_blur(mut f v3d.Frame, focus f32, range f32, radius i32) bool {
	if !owns_frame(f) { return false }
	if !math.is_finite(focus) || !math.is_finite(range) || range <= 0 || radius < 0 {
		return fail(.invalid_argument, 'invalid depth blur parameters')
	}
	f.depth_blur(focus, range, radius)
	return true
}

@[export: 'v3d_frame_shift_rows']
fn shift_rows(mut f v3d.Frame, start i32, end i32, offset i32) bool {
	if !owns_frame(f) { return false }
	if end < start {
		return fail(.invalid_argument, 'invalid shift rows parameters')
	}
	f.shift_rows(start, end, offset)
	return true
}

@[export: 'v3d_frame_pan_blur']
fn pan_blur(mut f v3d.Frame, offset i32, radius i32, vertical bool) bool {
	if !owns_frame(f) { return false }
	if radius < 0 {
		return fail(.invalid_argument, 'invalid pan blur parameters')
	}
	f.pan_blur(offset, radius, vertical)
	return true
}

@[export: 'v3d_frame_zoom_blur']
fn zoom_blur(mut f v3d.Frame, zoom f32, spread f32, dx f32, dy f32) bool {
	if !owns_frame(f) { return false }
	if !math.is_finite(zoom) || !math.is_finite(spread) || zoom <= 0 || spread < 0
		|| !math.is_finite(dx) || !math.is_finite(dy) {
		return fail(.invalid_argument, 'invalid zoom blur parameters')
	}
	f.zoom_blur(zoom, spread, dx, dy)
	return true
}
