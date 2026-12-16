module v3d_c

import v3d

@[export: 'v3d_frame_enable_stats']
fn enable_stats(mut f v3d.Frame, enabled bool) bool {
	if !owns_frame(f) { return false }
	f.enable_stats(enabled)
	return true
}

@[export: 'v3d_frame_get_stats']
fn get_stats(f &v3d.Frame, mut out v3d.RenderStats) bool {
	if !owns_frame(f) { return false }
	if isnil(&out) { return fail(.invalid_argument, 'missing statistics output') }
	out = f.render_stats()
	return true
}
