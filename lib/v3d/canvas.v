module v3d

import math

// Canvas builds a texture in pixel coordinates. Colors are packed 0xRRGGBB.
// paint and rect replace pixels, while mask composites coverage over them.
pub struct Canvas {
pub:
	width  int
	height int
mut:
	rgb   []u8
	alpha []u8
}

pub fn new_canvas(width int, height int) !Canvas {
	if width < 1 || height < 1 || width > max_dimension || height > max_dimension {
		return error('canvas dimensions must be between 1 and ${max_dimension}')
	}
	return Canvas{width, height, []u8{len: width * height * 3}, []u8{len: width * height}}
}

// take_texture transfers the buffers without copying and resets the canvas.
pub fn (mut c Canvas) take_texture() Texture {
	t := Texture{ width: c.width, height: c.height, rgb: c.rgb, alpha: c.alpha }
	c = Canvas{}
	return t
}

@[inline]
fn (mut c Canvas) put(i int, rgb u32, alpha u8) {
	c.rgb[i * 3] = u8(rgb >> 16)
	c.rgb[i * 3 + 1] = u8(rgb >> 8)
	c.rgb[i * 3 + 2] = u8(rgb)
	c.alpha[i] = alpha
}

pub fn (mut c Canvas) paint(x int, y int, rgb u32, alpha u8) {
	if x >= 0 && x < c.width && y >= 0 && y < c.height {
		c.put(y * c.width + x, rgb, alpha)
	}
}

pub fn (mut c Canvas) rect(x int, y int, w int, h int, rgb u32, alpha u8) {
	if w <= 0 || h <= 0 { return }
	left, top := math.max(x, 0), math.max(y, 0)
	right := int(math.min(i64(c.width), i64(x) + w))
	bottom := int(math.min(i64(c.height), i64(y) + h))
	if left >= right || top >= bottom { return }
	start := top * c.width + left
	n := right - left
	// Fill the first scanline once, then copy both planes in bulk.
	for i in start .. start + n { c.put(i, rgb, alpha) }
	for row in top + 1 .. bottom {
		i := row * c.width + left
		copy(mut c.rgb[3 * i..3 * (i + n)], c.rgb[3 * start..3 * (start + n)])
		copy(mut c.alpha[i..i + n], c.alpha[start..start + n])
	}
}

// mask draws one byte of alpha per pixel. Invalid mask sizes are ignored.
pub fn (mut c Canvas) mask(x int, y int, w int, h int, coverage []u8, rgb u32) {
	if w <= 0 || h <= 0 || i64(w) * h != coverage.len { return }
	for row in math.max(y, 0) .. int(math.min(i64(c.height), i64(y) + h)) {
		for col in math.max(x, 0) .. int(math.min(i64(c.width), i64(x) + w)) {
			a := int(coverage[(row - y) * w + (col - x)])
			if a == 0 { continue }
			i := row * c.width + col
			b := int(c.alpha[i]) * (255 - a) / 255
			if b == 0 {
				c.put(i, rgb, u8(a))
				continue
			}
			for k in 0 .. 3 {
				p := 3 * i + k
				c.rgb[p] = u8((int(u8(rgb >> (16 - 8 * k))) * a + int(c.rgb[p]) * b) / (a + b))
			}
			c.alpha[i] = u8(a + b)
		}
	}
}

// coverage returns the alpha of a pixel, or zero outside the texture.
pub fn (t &Texture) coverage(x int, y int) u8 {
	if x < 0 || y < 0 || x >= t.width || y >= t.height { return 0 }
	return if t.alpha.len == 0 { u8(255) } else { t.alpha[y * t.width + x] }
}
