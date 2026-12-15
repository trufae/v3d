module stiv

import math

// Viewport uses terminal cells, with zero-based offsets from the top left.
pub struct Viewport {
pub:
	left    int
	top     int
	columns int
	rows    int
}

// fit centers the image assuming each terminal cell is twice as tall as it is wide.
pub fn fit(width int, height int, columns int, rows int) !Viewport {
	if width < 1 || height < 1 || columns < 1 || rows < 1 {
		return error('STIV image and terminal dimensions must be positive')
	}
	w := int(math.clamp(f64(rows) * 2 * width / height, 1, columns))
	h := int(math.clamp(f64(w) * height / (2.0 * width) + 0.5, 1, rows))
	return Viewport{(columns - w) / 2, (rows - h) / 2, w, h}
}

// Text overlays printable ASCII at zero-based cell coordinates within the image.
// Lines clip at the edges. The last line drawn wins where two labels overlap.
pub struct Text {
pub:
	column     int
	row        int
	text       string
	foreground u32 = 0xffffff
	background u32
}

fn (mode Mode) text_color(rgb u32) u32 {
	if mode == .blocks_gray {
		return block_rgb([u8(rgb >> 16), u8(rgb >> 8), u8(rgb)]!, true)
	}
	return rgb
}

fn (options &RenderOptions) prepare_row(row int, mode Mode, mut cells []Cell) {
	for label in options.text {
		if label.row != row || label.column >= cells.len || label.column <= -label.text.len {
			continue
		}
		mut colors := [2]u32{}
		if mode.uses_color() {
			colors[1] = mode.text_color(label.foreground)
			if mode.uses_background() {
				colors[0] = mode.text_color(label.background)
			}
		}
		for i := math.max(0, -label.column); i < label.text.len && label.column + i < cells.len; i++ {
			ch := label.text[i]
			glyph := if ch >= 32 && ch <= 126 { rune(ch) } else { `?` }
			cells[label.column + i] = Cell{glyph, colors}
		}
	}
	encode_colors(mut cells, mode, options.color_depth)
}
