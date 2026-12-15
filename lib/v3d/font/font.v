module font

import math
import os
import v3d
import x.ttf

// Face caches supersampled TrueType glyphs by code point and em size.
pub struct Face {
mut:
	file  ttf.TTF_File
	cache map[u64]Glyph
}

struct Glyph {
	advance f32
	width   int
	height  int
	left    int
	top     int
	mask    []u8
}

// load opens a trusted TrueType font with quadratic outlines.
pub fn load(path string) !Face {
	bytes := os.read_bytes(path)!
	if bytes.len < 12 || bytes[..4] != [u8(0), 1, 0, 0] {
		return error('expected a TrueType font at ${path}')
	}
	mut face := Face{ file: ttf.TTF_File{ buf: bytes } }
	face.file.init()
	if face.file.units_per_em == 0 || face.file.cmaps.len == 0 {
		return error('unsupported font ${path}')
	}
	return face
}

fn (mut f Face) glyph(ch rune, size int) Glyph {
	if size < 1 || size > 1024 { return Glyph{} }
	key := u64(size) << 32 | u64(ch)
	if g := f.cache[key] { return g }
	idx := f.file.map_code(int(ch))
	advance, _ := f.file.get_horizontal_metrics(idx)
	scale := f32(size) / f.file.units_per_em
	if ch == ` ` {
		return Glyph{ advance: advance * scale }
	}
	// Rasterize one glyph at a time so fractional advances never drift.
	data := f.file.read_glyph(idx)
	left := int(math.floor(data.x_min * scale)) - 1
	top := -int(math.ceil(data.y_max * scale)) - 1
	w := int(math.ceil(data.x_max * scale)) - left + 2
	h := -int(math.floor(data.y_min * scale)) - top + 2
	if w < 1 || h < 1 || w > 4096 || h > 4096 { return Glyph{} }
	ss := if size < 100 { 4 } else { 2 }
	mut pixels := []u8{len: w * h * ss * ss}
	mut bmp := ttf.BitMap{
		tf:       &f.file
		buf:      pixels.data
		buf_size: pixels.len
		width:    w * ss
		height:   h * ss
		bp:       1
		scale:    scale * ss
	}
	bmp.init_filler()
	bmp.set_pos(-left * ss, -top * ss)
	bmp.draw_text(ch.str())
	mut mask := []u8{len: w * h}
	for y in 0 .. h {
		for x in 0 .. w {
			mut sum := 0
			for j in 0 .. ss {
				for i in 0 .. ss { sum += pixels[((y * ss + j) * w + x) * ss + i] }
			}
			mask[y * w + x] = u8(sum / (ss * ss))
		}
	}
	g := Glyph{advance * scale, w, h, left, top, mask}
	f.cache[key] = g
	return g
}

pub fn (mut f Face) width(text string, size int) f32 {
	mut pen := f32(0)
	for ch in text.runes() { pen += f.glyph(ch, size).advance }
	return pen
}

// draw paints a single line at a pixel baseline and returns the next pen position.
pub fn (mut f Face) draw(mut canvas v3d.Canvas, text string, x f32, baseline int, size int, rgb u32) f32 {
	mut pen := x
	for ch in text.runes() {
		g := f.glyph(ch, size)
		canvas.mask(int(math.round(pen)) + g.left, baseline + g.top, g.width, g.height, g.mask, rgb)
		pen += g.advance
	}
	return pen
}

// label builds a transparent single-line texture with optional pixel padding.
pub fn (mut f Face) label(text string, size int, rgb u32, pad int) !v3d.Texture {
	if pad < 0 || pad > 2048 || size < 1 || size > 1024 {
		return error('invalid label padding or size')
	}
	mut left, mut top, mut right, mut bottom := 0, 0, 0, 0
	mut pen := f32(0)
	for ch in text.runes() {
		g := f.glyph(ch, size)
		left = math.min(left, int(math.round(pen)) + g.left)
		top = math.min(top, g.top)
		right = math.max(right, int(math.round(pen)) + g.left + g.width)
		bottom = math.max(bottom, g.top + g.height)
		pen += g.advance
	}
	w := math.max(int(math.ceil(pen)), right) - left
	mut canvas := v3d.new_canvas(math.max(1, w + 2 * pad), math.max(1, bottom - top + 2 * pad))!
	f.draw(mut canvas, text, pad - left, pad - top, size, rgb)
	return canvas.take_texture()
}
