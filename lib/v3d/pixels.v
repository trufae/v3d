module v3d

pub enum PixelFormat {
	rgb8
	rgba8
	bgra8
}

fn (format PixelFormat) channels() int {
	return if format == .rgb8 { 3 } else { 4 }
}

fn (f &Frame) pixel_stride(length int, stride int, format PixelFormat) !int {
	if f.width == 0 { return error('create a frame before writing pixels') }
	row := f.width * format.channels()
	step := if stride == 0 { row } else { stride }
	// Check the last row without multiplying an arbitrary stride by height.
	if step < row || length < row || (f.height > 1 && step > (length - row) / (f.height - 1)) {
		return error('invalid pixel stride or insufficient buffer space')
	}
	return step
}

// All destinations have been checked by pixel_stride or allocated by new_frame.
@[direct_array_access; inline]
fn (format PixelFormat) store(mut dst []u8, at int, r u8, g u8, b u8) {
	dst[at] = if format == .bgra8 { b } else { r }
	dst[at + 1] = g
	dst[at + 2] = if format == .bgra8 { r } else { b }
	if format != .rgb8 { dst[at + 3] = 255 }
}

// copy_pixels copies finished pixels, including overlays. A stride of zero
// packs rows tightly. The output is opaque and padding bytes are untouched.
pub fn (f &Frame) copy_pixels(mut dst []u8, stride int, format PixelFormat) ! {
	step := f.pixel_stride(dst.len, stride, format)!
	row := 3 * f.width
	if format == .rgb8 && step == row {
		copy(mut dst, f.pixels)
		return
	}
	for y in 0 .. f.height {
		start := y * step
		if format == .rgb8 {
			copy(mut dst[start..start + row], f.pixels[y * row..(y + 1) * row])
			continue
		}
		for x in 0 .. f.width {
			src := y * row + x * 3
			format.store(mut dst, start + x * 4, f.pixels[src], f.pixels[src + 1], f.pixels[src + 2])
		}
	}
}

// finish_into converts linear colors directly into caller memory. It does
// not change the last packed RGB image returned by rgb().
pub fn (mut f Frame) finish_into(options PostProcess, mut dst []u8, stride int, format PixelFormat) ! {
	step := f.pixel_stride(dst.len, stride, format)!
	f.convert_pixels(options, mut dst, step, format)
}
