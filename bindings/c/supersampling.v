module v3d_c

import v3d

@[export:'v3d_frame_set_supersampling']
fn set_supersampling(mut f v3d.Frame, n i32) bool {
	if !owns_frame(f) { return false }
	f.set_supersampling(n) or { return fail(.invalid_argument, err.msg()) }
	return true
}
