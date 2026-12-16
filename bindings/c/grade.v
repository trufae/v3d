module v3d_c

import math
import v3d

struct CGrade {
	gain f32
	flash v3d.Color
	vignette f32
	grain f32
	seed u32
	split i32
}

@[export: 'v3d_grade_default']
fn grade_default() CGrade {
	return CGrade{gain: v3d.Grade{}.gain}
}

@[export: 'v3d_frame_finish_linear']
fn finish_linear(mut f v3d.Frame, g &CGrade) bool {
	if !owns_frame(f) { return false }
	if isnil(g) {
		f.finish_linear(v3d.Grade{})
		return true
	}
	if !math.is_finite(g.gain) || !finite_color(g.flash) || !math.is_finite(g.vignette)
		|| !math.is_finite(g.grain) {
		return fail(.invalid_argument, 'expected finite grade settings')
	}
	f.finish_linear(v3d.Grade{
		gain: g.gain
		flash: g.flash
		vignette: g.vignette
		grain: g.grain
		seed: g.seed
		split: g.split
	})
	return true
}
