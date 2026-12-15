module v3d

import math

// filter applies a custom screen-space effect before finish. Depth and
// picking stay unchanged, as with the other compositing operations.
pub fn (mut f Frame) filter(effect fn (int, int, Color) Color) {
	for y in 0 .. f.height {
		for x in 0 .. f.width {
			i := y * f.width + x
			f.colors[i] = effect(x, y, f.colors[i])
		}
	}
}

// composite scales another frame to this one with bilinear filtering.
// Both color buffers are linear, so HDR highlights survive the operation.
pub fn (mut f Frame) composite(layer &Frame, blend Blend) {
	if layer.width == 0 || f.width == 0 { return }
	opacity := math.min(f32(1), positive(blend.opacity))
	if opacity == 0 { return }
	sx, sy := f32(layer.width) / f.width, f32(layer.height) / f.height
	keep := if blend.additive { f32(1) } else { 1 - opacity }
	tint := blend.tint.scale(opacity)
	if f.width == layer.width && f.height == layer.height {
		for i, mut pixel in f.colors {
			pixel = pixel.scale(keep) + layer.colors[i].multiply(tint)
		}
		return
	}
	// Each row of a small glow or reflection buffer contributes to many
	// output rows. Stretch it horizontally just once and reuse both spans.
	mut above := []Color{len: f.width}
	mut below := []Color{len: f.width}
	mut last := -2
	for y in 0 .. f.height {
		v := f32(math.clamp((f32(y) + 0.5) * sy - 0.5, 0, layer.height - 1))
		row := int(v)
		if row != last {
			if row == last + 1 {
				unsafe { above, below = below, above } // Swap two disjoint buffers without copying.
			} else {
				layer.stretch_row(row, sx, mut above)
			}
			layer.stretch_row(math.min(row + 1, layer.height - 1), sx, mut below)
			last = row
		}
		for x, mut pixel in f.colors[y * f.width..(y + 1) * f.width] {
			p := above[x].mix(below[x], v - row)
			pixel = pixel.scale(keep) + p.multiply(tint)
		}
	}
}

fn (f &Frame) stretch_row(y int, scale f32, mut out []Color) {
	for x, mut pixel in out {
		u := f32(math.clamp((f32(x) + 0.5) * scale - 0.5, 0, f.width - 1))
		i := int(u)
		pixel = f.colors[y * f.width + i].mix(f.colors[y * f.width + math.min(i + 1, f.width - 1)], u - i)
	}
}

@[inline]
fn (f &Frame) lookup(x f32, y f32) Color {
	s := f32(math.clamp(x, 0, f32(f.width - 1)))
	t := f32(math.clamp(y, 0, f32(f.height - 1)))
	u, v := int(s), int(t)
	i := v * f.width + u
	j := if u + 1 < f.width { i + 1 } else { i }
	d := if v + 1 < f.height { f.width } else { 0 }
	return f.colors[i].mix(f.colors[j], s - u).mix(f.colors[i + d].mix(f.colors[j + d], s - u), t - v)
}

fn (mut f Frame) reserve_scratch() {
	if f.scratch.len != f.colors.len { f.scratch = []Color{len: f.colors.len} }
}

// box_pass is separable. The sliding sum makes runtime independent of
// the kernel width, even on long camera whips.
fn box_pass(src []Color, mut dst []Color, width int, height int, radius int, vertical bool) {
	lines := if vertical { width } else { height }
	count := if vertical { height } else { width }
	step := if vertical { width } else { 1 }
	r := math.min(radius, count - 1)
	scale := f32(1) / (2 * r + 1)
	for line in 0 .. lines {
		start := if vertical { line } else { line * width }
		mut sum := src[start].scale(r + 1)
		for j in 1 .. r + 1 { sum = sum + src[start + j * step] }
		for j in 0 .. count {
			dst[start + j * step] = sum.scale(scale)
			sum = sum + src[start + math.min(count - 1, j + r + 1) * step] + src[start + math.max(0, j - r) * step].scale(-1)
		}
	}
}

pub fn (mut f Frame) soften(radius int) {
	if radius <= 0 || f.width == 0 { return }
	f.reserve_scratch()
	box_pass(f.colors, mut f.scratch, f.width, f.height, radius, false)
	box_pass(f.scratch, mut f.colors, f.width, f.height, radius, true)
}

// depth_blur mixes the original image with progressively wider blurs.
// range is the world-space distance from focus to maximum defocus.
pub fn (mut f Frame) depth_blur(focus f32, range f32, radius int) {
	if f.width == 0 || range <= 0 || radius <= 0 { return }
	if f.bloom.len != f.colors.len { f.bloom = []Color{len: f.colors.len} }
	copy(mut f.bloom, f.colors)
	f.soften(math.max(1, radius / 4))
	for i, z in f.depths {
		f.bloom[i] = f.bloom[i].mix(f.colors[i], math.min(f32(1), 2 * math.abs(z - focus) / range))
	}
	f.soften(radius)
	for i, z in f.depths {
		f.colors[i] = f.bloom[i].mix(f.colors[i], f32(math.clamp(2 * math.abs(z - focus) / range - 1, 0, 1)))
	}
}

// highlights downsamples a frame into this layer and extracts the energy
// above threshold for each channel. Typically used with soften and composite.
pub fn (mut f Frame) highlights(source &Frame, threshold f32) {
	if f.width == 0 || source.width < f.width || source.height < f.height { return }
	for y in 0 .. f.height {
		y0, y1 := y * source.height / f.height, (y + 1) * source.height / f.height
		for x in 0 .. f.width {
			x0, x1 := x * source.width / f.width, (x + 1) * source.width / f.width
			mut acc := Color{}
			for j in y0 .. y1 {
				for i in x0 .. x1 {
					acc = acc + source.colors[j * source.width + i]
				}
			}
			c := acc.scale(f32(1) / ((x1 - x0) * (y1 - y0)))
			f.colors[y * f.width + x] = color(math.max(f32(0), c.r - threshold),
				math.max(f32(0), c.g - threshold), math.max(f32(0), c.b - threshold))
		}
	}
}

// shift_rows wraps a horizontal strip, useful for scrolling or scanline effects.
pub fn (mut f Frame) shift_rows(start int, end int, offset int) {
	if f.width == 0 || offset == 0 { return }
	f.reserve_scratch()
	dx := (offset % f.width + f.width) % f.width
	for y in math.max(start, 0) .. math.min(end, f.height) {
		i := y * f.width
		copy(mut f.scratch[..f.width], f.colors[i..i + f.width])
		copy(mut f.colors[i..i + dx], f.scratch[f.width - dx..f.width])
		copy(mut f.colors[i + dx..i + f.width], f.scratch[..f.width - dx])
	}
}

// pan_blur wraps the frame by an offset in pixels and applies a directional blur.
pub fn (mut f Frame) pan_blur(offset int, radius int, vertical bool) {
	if f.width == 0 { return }
	f.reserve_scratch()
	if vertical {
		dy := (offset % f.height + f.height) % f.height
		for y in 0 .. f.height {
			i, j := y * f.width, ((y + dy) % f.height) * f.width
			copy(mut f.scratch[j..j + f.width], f.colors[i..i + f.width])
		}
		f.scratch, f.colors = f.colors, f.scratch
	} else {
		f.shift_rows(0, f.height, offset)
	}
	if radius > 0 {
		box_pass(f.colors, mut f.scratch, f.width, f.height, radius, vertical)
		f.scratch, f.colors = f.colors, f.scratch
	}
}

// zoom_blur samples a range of magnifications about the screen center.
// Offsets in pixels allow the same operation to animate camera shake.
pub fn (mut f Frame) zoom_blur(zoom f32, spread f32, dx f32, dy f32) {
	if f.width == 0 || !math.is_finite(zoom) || zoom <= 0 || !math.is_finite(spread)
		|| spread < 0 || !math.is_finite(dx) || !math.is_finite(dy) {
		return
	}
	f.reserve_scratch()
	cx, cy := f32(f.width - 1) * 0.5, f32(f.height - 1) * 0.5
	n := if spread > 0.004 { 6 } else { 1 }
	for y in 0 .. f.height {
		for x in 0 .. f.width {
			mut sum := Color{}
			for i in 0 .. n {
				s := 1 / (zoom + spread * i / n)
				sum = sum + f.lookup(cx + (x - cx - dx) * s, cy + (y - cy - dy) * s)
			}
			f.scratch[y * f.width + x] = sum.scale(f32(1) / n)
		}
	}
	f.scratch, f.colors = f.colors, f.scratch
}

pub struct Grade {
pub:
	gain     f32 = 1
	flash    Color
	vignette f32
	grain    f32
	seed     u32
	split    int // Red and blue displacement in pixels.
}

// finish_linear converts directly to clamped RGB8 for display-referred
// artwork. Unlike finish, this applies neither tone mapping nor gamma.
pub fn (mut f Frame) finish_linear(g Grade) {
	if f.width == 0 { return }
	d := int(math.clamp(g.split, -f.width, f.width))
	mut seed := g.seed
	for y in 0 .. f.height {
		dy := (f32(y) / f.height - 0.5) / 0.75
		for x in 0 .. f.width {
			i := y * f.width + x
			dx := (f32(x) / f.width - 0.5) / 0.62
			shade := f32(math.clamp(1 - g.vignette * math.max(f32(0), 0.75 * (dx * dx + dy * dy) - 0.15), 0, 1))
			seed = seed * 1664525 + 1013904223
			noise := (f32(seed >> 16) / 32768 - 1) * g.grain
			c := color(f.colors[y * f.width + int(math.clamp(x + d, 0, f.width - 1))].r, f.colors[i].g,
				f.colors[y * f.width + int(math.clamp(x - d, 0, f.width - 1))].b).scale(g.gain * shade) + g.flash
			f.pixels[i * 3] = linear_byte(c.r + noise)
			f.pixels[i * 3 + 1] = linear_byte(c.g + noise)
			f.pixels[i * 3 + 2] = linear_byte(c.b + noise)
		}
	}
}

@[inline]
fn linear_byte(c f32) u8 {
	return u8(255 * math.min(f32(1), positive(c)) + 0.5)
}
