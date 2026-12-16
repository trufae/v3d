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
	strength := positive(options.bloom)
	if strength > 0 && f.bloom.len != f.colors.len {
		f.bloom = []Color{len: f.colors.len}
		f.scratch = []Color{len: f.colors.len}
	}
	if strength > 0 {
		for i, pixel in f.colors {
			peak := pixel.peak()
			f.bloom[i] = if peak > 0.7 { pixel.scale((peak - 0.7) / peak) } else { Color{} }
		}
		blur(f.bloom, mut f.scratch, f.width, f.height, false)
		blur(f.scratch, mut f.bloom, f.width, f.height, true)
	}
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

fn blur(source []Color, mut dest []Color, width int, height int, vertical bool) {
	for y in 0 .. height {
		for x in 0 .. width {
			mut sum := Color{}
			for d in -2 .. 3 {
				sx := if vertical { x } else { math.max(0, math.min(x + d, width - 1)) }
				sy := if vertical { math.max(0, math.min(y + d, height - 1)) } else { y }
				sum = sum + source[sy * width + sx]
			}
			dest[y * width + x] = sum.scale(0.2)
		}
	}
}
