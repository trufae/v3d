module v3d_c

import v3d

@[export: 'v3d_color_rgb']
fn color_rgb(r f32, g f32, b f32) v3d.Color {
	return v3d.color(r, g, b)
}

@[export: 'v3d_color_rgb8']
fn color_rgb8(r u8, g u8, b u8) v3d.Color {
	return v3d.rgb8(r, g, b)
}

@[export: 'v3d_color_rgb24']
fn color_rgb24(packed u32) v3d.Color {
	return v3d.rgb24(packed)
}

@[export: 'v3d_color_to_rgb8']
fn color_to_rgb8(color v3d.Color, out &u8) bool {
	if isnil(out) { return fail(.invalid_argument, 'missing RGB output') }
	bytes := color.rgb8()
	unsafe {
		for i in 0 .. 3 { out[i] = bytes[i] }
	}
	return true
}

@[export: 'v3d_color_to_rgb24']
fn color_to_rgb24(color v3d.Color) u32 {
	return color.rgb24()
}
