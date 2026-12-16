module v3d

import math

pub enum TextureFilter {
	nearest
	linear
}

pub struct Texture {
	wrap_u WrapMode
	wrap_v WrapMode
	space ColorSpace
	levels []Texture
	rgb []u8
	// An empty mask means every texel is opaque.
	alpha []u8
pub:
	width  int
	height int
}

// texture copies packed, row-major RGB8 texels. Values are treated as linear RGB.
pub fn texture(width int, height int, rgb []u8) !Texture {
	if width < 1 || height < 1 || i64(width) * height != rgb.len / 3 || rgb.len % 3 != 0 {
		return error('texture dimensions do not match the RGB buffer')
	}
	return Texture{
		width:  width
		height: height
		rgb:    rgb.clone()
	}
}

// texture_alpha copies packed RGB8 texels plus a matching coverage mask. Use it
// with Material.alpha_test for cutout surfaces such as sprites and grates.
pub fn texture_alpha(width int, height int, rgb []u8, alpha []u8) !Texture {
	if width < 1 || height < 1 || i64(width) * height != rgb.len / 3 || rgb.len % 3 != 0 {
		return error('texture dimensions do not match the RGB buffer')
	}
	if alpha.len != 0 && alpha.len != width * height {
		return error('texture alpha mask must have one byte per texel')
	}
	return Texture{
		width:  width
		height: height
		rgb:    rgb.clone()
		alpha:  if alpha.len > 0 { alpha.clone() } else { []u8{} }
	}
}

// alpha_at returns the coverage of a texel, or 255 when the texture has no mask.
pub fn (t &Texture) alpha_at(u f32, v f32) u8 {
	if t.alpha.len == 0 {
		return 255
	}
	if !math.is_finite(u) || !math.is_finite(v) {
		return 0
	}
	x := math.min(int(t.wrap_u.coordinate(u) * t.width), t.width - 1)
	y := math.min(int(t.wrap_v.coordinate(v) * t.height), t.height - 1)
	return t.alpha[y * t.width + x]
}

// sample uses nearest-neighbor filtering with the configured wrap modes.
pub fn (t &Texture) sample(u f32, v f32) Color {
	if t.rgb.len == 0 || !math.is_finite(u) || !math.is_finite(v) {
		return Color{1, 1, 1}
	}
	x := math.min(int(t.wrap_u.coordinate(u) * t.width), t.width - 1)
	y := math.min(int(t.wrap_v.coordinate(v) * t.height), t.height - 1)
	return t.texel(x, y)
}

// sample_linear bilinearly filters the texture with the configured wrap modes.
pub fn (t &Texture) sample_linear(u f32, v f32) Color {
	return t.bilinear(u, v, false)
}

fn (t &Texture) bilinear(u f32, v f32, clamp_v bool) Color {
	if t.rgb.len == 0 || !math.is_finite(u) || !math.is_finite(v) {
		return Color{1, 1, 1}
	}
	x0, x1, tx := texel_span(t.wrap_u.coordinate(u), t.width, t.wrap_u != .repeat)
	y := if clamp_v { math.clamp(v, 0, 1) } else { t.wrap_v.coordinate(v) }
	y0, y1, ty := texel_span(y, t.height, clamp_v || t.wrap_v != .repeat)
	return t.texel(x0, y0).mix(t.texel(x1, y0), tx).mix(t.texel(x0, y1).mix(t.texel(x1, y1), tx),
		ty)
}

fn wrap(value f32) f64 {
	return f64(value) - math.floor(value)
}

fn texel_span(uv f64, size int, clamp_edge bool) (int, int, f32) {
	p := uv * size - 0.5
	base := int(math.floor(p))
	weight := f32(p - base)
	if clamp_edge {
		return math.max(0, base), math.min(size - 1, base + 1), weight
	}
	return if base < 0 { size - 1 } else { base }, if base + 1 == size { 0 } else { base + 1 }, weight
}

fn (t &Texture) texel(x int, y int) Color {
	at := (y * t.width + x) * 3
	if t.space == .srgb {
		return color(decode_srgb(t.rgb[at]), decode_srgb(t.rgb[at+1]), decode_srgb(t.rgb[at+2]))
	}
	return rgb8(t.rgb[at], t.rgb[at + 1], t.rgb[at + 2])
}

// height_gradient differentiates the same bilinear surface used by sample_linear.
fn (t &Texture) height_gradient(u f32, v f32) (f32, f32) {
	if !math.is_finite(u) || !math.is_finite(v) {
		return 0, 0
	}
	x0, x1, tx := texel_span(t.wrap_u.coordinate(u), t.width, t.wrap_u != .repeat)
	y0, y1, ty := texel_span(t.wrap_v.coordinate(v), t.height, t.wrap_v != .repeat)
	h00 := f32(t.rgb[(y0 * t.width + x0) * 3])
	h10 := f32(t.rgb[(y0 * t.width + x1) * 3])
	h01 := f32(t.rgb[(y1 * t.width + x0) * 3])
	h11 := f32(t.rgb[(y1 * t.width + x1) * 3])
	du := ((1 - ty) * (h10 - h00) + ty * (h11 - h01)) * t.width / 255
	dv := ((1 - tx) * (h01 - h00) + tx * (h11 - h10)) * t.height / 255
	return du * t.wrap_u.slope(u), dv * t.wrap_v.slope(v)
}
