module v3d_c

import v3d

@[export:'v3d_frame_draw_debug']
fn draw_debug(mut f v3d.Frame, s &CScene, mode i32, tint v3d.Color, length f32) bool {
	if !owns_frame(f) || !owns_scene(s) { return false }
	kind := match mode {
		0 { v3d.DebugMode.wireframe }
		1 { v3d.DebugMode.normals }
		2 { v3d.DebugMode.bounds }
		else { return fail(.invalid_argument, 'unknown debug view') }
	}
	f.draw_debug(&s.data, kind, tint, length) or { return fail(.invalid_argument, err.msg()) }
	return true
}

@[export:'v3d_frame_visualize_depth']
fn show_depth(mut f v3d.Frame, near f32, far f32) bool {
	if !owns_frame(f) { return false }
	f.visualize_depth(near, far) or { return fail(.invalid_argument, err.msg()) }
	return true
}

@[export:'v3d_frame_visualize_ids']
fn show_ids(mut f v3d.Frame) bool {
	if !owns_frame(f) { return false }
	f.visualize_ids()
	return true
}
