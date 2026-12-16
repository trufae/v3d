module v3d

import math

pub enum WrapMode {
	repeat
	clamp
	mirror
}

pub enum ColorSpace {
	linear
	srgb
}

fn (mode WrapMode) coordinate(x f32) f64 {
	return match mode {
		.repeat { wrap(x) }
		.clamp { math.clamp(f64(x), 0, 1) }
		.mirror { 1 - math.abs(2 * wrap(x * 0.5) - 1) }
	}
}

fn (mode WrapMode) slope(x f32) f32 {
	if mode == .mirror && wrap(x * 0.5) > 0.5 { return -1 }
	return 1
}

fn decode_srgb(b u8) f32 {
	x := f64(b) / 255
	return f32(if x <= 0.04045 { x / 12.92 } else { math.pow((x + 0.055) / 1.055, 2.4) })
}

// with_sampling preserves the uploaded bytes and returns a new sampling configuration.
pub fn (t &Texture) with_sampling(u WrapMode, v WrapMode, space ColorSpace, mipmaps bool) Texture {
	base := Texture{ ...t, wrap_u: u, wrap_v: v, space: space, levels: []Texture{} }
	if !mipmaps { return base }
	mut levels := []Texture{}
	mut current := base
	for current.width > 1 || current.height > 1 {
		current = current.half_size()
		levels << current
	}
	return Texture{ ...base, levels: levels }
}

pub fn (t &Texture) mip_count() int {
	return if t.width > 0 { 1 + t.levels.len } else { 0 }
}

pub fn (t &Texture) mip_level(level int) ?Texture {
	if level < 0 || level >= t.mip_count() { return none }
	if level == 0 { return *t }
	return t.levels[level - 1]
}

// Average premultiplied linear texels. Include the last row/column for odd sizes.
fn (t &Texture) half_size() Texture {
	w, h := math.max(1, t.width / 2), math.max(1, t.height / 2)
	mut rgb := []u8{len: 3 * w * h}
	mut mask := []u8{len: if t.alpha.len > 0 { w * h } else { 0 }}
	for y in 0 .. h {
		y0, y1 := int(i64(y) * t.height / h), int(i64(y + 1) * t.height / h)
		for x in 0 .. w {
			x0, x1 := int(i64(x) * t.width / w), int(i64(x + 1) * t.width / w)
			mut sum := Color{}
			mut coverage := 0
			for j in y0 .. y1 {
				for i in x0 .. x1 {
					alpha := if mask.len > 0 { int(t.alpha[j * t.width + i]) } else { 255 }
					sum = sum + t.texel(i, j).scale(alpha)
					coverage += alpha
				}
			}
			index := y * w + x
			if coverage > 0 {
				bytes := sum.scale(f32(1) / coverage).rgb8()
				for k in 0 .. 3 { rgb[index * 3 + k] = bytes[k] }
			}
			if mask.len > 0 {
				n := (x1 - x0) * (y1 - y0)
				mask[index] = u8((coverage + n / 2) / n)
			}
		}
	}
	return Texture{ width: w, height: h, rgb: rgb, alpha: mask, wrap_u: t.wrap_u, wrap_v: t.wrap_v }
}

// Differentiate the perspective-correct UV quotient at this sample. Choose
// the nearest level from the larger of the two screen-space footprints.
fn (t &Texture) raster_level(a ScreenVertex, b ScreenVertex, c ScreenVertex, w Vec3, scale f32) int {
	u := vec3(a.vertex.u, b.vertex.u, c.vertex.u)
	v := vec3(a.vertex.v, b.vertex.v, c.vertex.v)
	x, y := w.dot(u), w.dot(v)
	du := (u - vec3(x, x, x)).scale(t.width)
	dv := (v - vec3(y, y, y)).scale(t.height)
	dx := vec3((c.point.y - b.point.y) * a.inv_z, (a.point.y - c.point.y) * b.inv_z, (b.point.y - a.point.y) * c.inv_z).scale(scale)
	dy := vec3((b.point.x - c.point.x) * a.inv_z, (c.point.x - a.point.x) * b.inv_z, (a.point.x - b.point.x) * c.inv_z).scale(scale)
	ux, vx, uy, vy := du.dot(dx), dv.dot(dx), du.dot(dy), dv.dot(dy)
	area := math.max(ux * ux + vx * vx, uy * uy + vy * vy)
	if area < 2 || !math.is_finite(area) { return 0 }
	return math.min(t.levels.len, int(0.5 * math.log2(area) + 0.5))
}
