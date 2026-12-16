module v3d

import math

// Color stores linear RGB. Components above 1 contribute to HDR highlights.
pub struct Color {
pub:
	r f32
	g f32
	b f32
}

pub fn color(r f32, g f32, b f32) Color {
	return Color{r, g, b}
}

// rgb8 decodes linear RGB bytes, matching texture data.
@[inline]
pub fn rgb8(r u8, g u8, b u8) Color {
	return color(f32(r) / 255, f32(g) / 255, f32(b) / 255)
}

// rgb24 decodes 0xRRGGBB and ignores the high byte.
pub fn rgb24(packed u32) Color {
	return rgb8(u8(packed >> 16), u8(packed >> 8), u8(packed))
}

@[inline]
fn linear_byte(c f32) u8 {
	return u8(255 * math.min(f32(1), positive(c)) + 0.5)
}

// rgb8 clamps and rounds linear channels. Nonfinite values become zero.
pub fn (c Color) rgb8() [3]u8 {
	return [linear_byte(c.r), linear_byte(c.g), linear_byte(c.b)]!
}

pub fn (c Color) rgb24() u32 {
	return (u32(linear_byte(c.r)) << 16) | (u32(linear_byte(c.g)) << 8) | u32(linear_byte(c.b))
}

pub fn (a Color) + (b Color) Color {
	return color(a.r + b.r, a.g + b.g, a.b + b.b)
}

pub fn (a Color) multiply(b Color) Color {
	return color(a.r * b.r, a.g * b.g, a.b * b.b)
}

pub fn (a Color) scale(factor f32) Color {
	return color(a.r * factor, a.g * factor, a.b * factor)
}

pub fn (a Color) mix(b Color, t f32) Color {
	return a.scale(1 - t) + b.scale(t)
}

fn (c Color) peak() f32 {
	return math.max(c.r, math.max(c.g, c.b))
}
