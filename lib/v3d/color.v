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
