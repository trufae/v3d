module main

import math
import v3d.stiv

fn (mut p Movie) render_terminal(index int, area stiv.Viewport) []stiv.Text {
	p.captions.columns, p.captions.rows = area.columns, area.rows
	p.render(index)
	return p.captions.lines
}

// Type the existing caption cues directly into STIV cells. Rasterized small
// print would otherwise be reduced to a handful of indistinct pixels.
struct TerminalCaptions {
mut:
	columns int
	rows    int
	lines   []stiv.Text
}

fn (mut overlay TerminalCaptions) add(text string, t f32, start f32, end f32, c Caption) {
	ascii := text.replace('—', '-').replace('·', '*')
	mut first := 0
	mut last := 0
	for i in 0 .. ascii.len {
		if t < start + c.stagger * i { break }
		if t > end + 0.125 + c.stagger * i * 0.5 { first++ }
		last++
	}
	if first >= last { return }
	x := int(c.x * overlay.columns / 1920) - if c.center { ascii.len / 2 } else { 0 }
	col := math.max(0, math.min(x, overlay.columns - ascii.len))
	mut row := int(c.y * overlay.rows / 1080)
	for line in overlay.lines {
		if row == line.row && col < line.column + line.text.len && col + ascii.len > line.column {
			row++
		}
	}
	if row >= overlay.rows { return }
	overlay.lines << stiv.Text{
		column:     col + first
		row:        row
		text:       ascii[first..last]
		foreground: pack(c.tint)
	}
}
