module v3d

import math

pub struct PostProcess {
pub:
	bloom    f32
	exposure f32 = 1
}

// finish applies optional bloom, hue-preserving tone mapping and RGB8 conversion.
pub fn (mut f Frame) finish(options PostProcess) {
	f.convert_pixels(options, mut f.pixels, f.width * 3, .rgb8)
}

fn (mut f Frame) convert_pixels(options PostProcess, mut dst []u8, stride int, format PixelFormat) {
	start := f.finish_start()
	defer { f.finish_stats(start) }
	mut strength := positive(options.bloom)
	if strength > 0 && !f.prepare_bloom() { strength = 0 }
	exposure := f64(positive(options.exposure))
	channels := format.channels()
	for y in 0 .. f.height {
		for x in 0 .. f.width {
			i := y * f.width + x
			pixel := f.colors[i]
			c := if strength > 0 { pixel + f.bloom[i].scale(strength) } else { pixel }
			peak := f64(positive(c.peak()))
			// Scaling all channels by the same factor preserves hue in bright colors.
			scale := exposure / (1 + peak * exposure)
			format.store(mut dst, y * stride + x * channels, channel(c.r, scale), channel(c.g, scale),
				channel(c.b, scale))
		}
	}
}

fn positive(value f32) f32 {
	return if value > 0 && math.is_finite(value) { value } else { f32(0) }
}

fn channel(value f32, scale f64) u8 {
	return u8(255 * math.sqrt(math.min(f64(positive(value)) * scale, 1.0)))
}

// A five-tap blur only spreads highlights two pixels in each direction.
// Keep the original addition order and replicate pixels at the frame edges.
@[direct_array_access]
fn (mut f Frame) prepare_bloom() bool {
	if f.bloom.len != f.colors.len { f.bloom = []Color{len: f.colors.len} }
	f.reserve_scratch()
	w, h := f.width, f.height
	mut top, mut bottom := h, 0
	for y in 0 .. h {
		row := y * w
		mut left, mut right := w, 0
		for x in 0 .. w {
			i := row + x
			pixel := f.colors[i]
			peak := pixel.peak()
			f.scratch[i] = Color{}
			if peak > 0.7 {
				f.bloom[i] = pixel.scale((peak - 0.7) / peak)
				left = math.min(left, x)
				right = x + 1
			} else {
				f.bloom[i] = Color{}
			}
		}
		if right == 0 { continue }
		top = math.min(top, y)
		bottom = y + 1
		for x in math.max(0, left - 2) .. math.min(w, right + 2) {
			f.scratch[row + x] = (f.bloom[row + math.max(0, x - 2)] +
				f.bloom[row + math.max(0, x - 1)] + f.bloom[row + x] +
				f.bloom[row + math.min(w - 1, x + 1)] + f.bloom[row + math.min(w - 1, x + 2)]).scale(0.2)
		}
	}
	if bottom == 0 { return false }
	for y in math.max(0, top - 2) .. math.min(h, bottom + 2) {
		a, b := math.max(0, y - 2) * w, math.max(0, y - 1) * w
		d, e := math.min(h - 1, y + 1) * w, math.min(h - 1, y + 2) * w
		row := y * w
		for x in 0 .. w {
			f.bloom[row + x] = (f.scratch[a + x] + f.scratch[b + x] + f.scratch[row + x] +
				f.scratch[d + x] + f.scratch[e + x]).scale(0.2)
		}
	}
	return true
}
