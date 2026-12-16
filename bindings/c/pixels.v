module v3d_c

import v3d

fn output_format(dst &u8, length uint, stride uint, format i32) !v3d.PixelFormat {
	if isnil(dst) || length > max_i32 || stride > max_i32 {
		return error('invalid pixel buffer')
	}
	return match format {
		0 { v3d.PixelFormat.rgb8 }
		1 { v3d.PixelFormat.rgba8 }
		2 { v3d.PixelFormat.bgra8 }
		else { error('unknown pixel format') }
	}
}

@[export: 'v3d_frame_copy_pixels']
fn frame_copy_pixels(frame &v3d.Frame, dst &u8, length uint, stride uint, format i32) bool {
	if !owns_frame(frame) { return false }
	layout := output_format(dst, length, stride, format) or { return fail(.invalid_argument, err.msg()) }
	mut out := unsafe { dst.vbytes(int(length)) }
	frame.copy_pixels(mut out, int(stride), layout) or { return fail(.invalid_argument, err.msg()) }
	return true
}

@[export: 'v3d_frame_finish_into']
fn frame_finish_into(mut frame v3d.Frame, exposure f32, bloom f32, dst &u8, length uint, stride uint, format i32) bool {
	if !owns_frame(frame) { return false }
	layout := output_format(dst, length, stride, format) or { return fail(.invalid_argument, err.msg()) }
	mut out := unsafe { dst.vbytes(int(length)) }
	frame.finish_into(v3d.PostProcess{ exposure: exposure, bloom: bloom }, mut out, int(stride), layout) or {
		return fail(.invalid_argument, err.msg())
	}
	return true
}
