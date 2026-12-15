module stiv

import math
import strings

pub enum ColorDepth {
	truecolor
	ansi256
}

@[params]
pub struct RenderOptions {
pub:
	color_depth ColorDepth
	text        []Text
}

const cube_levels = [0, 95, 135, 175, 215, 255]!

fn cube_index(value int) int {
	// The first interval is wider than the remaining 40-step intervals.
	return if value < 48 { 0 } else { (value - 35) / 40 }
}

fn square(value int) int {
	return value * value
}

// ansi256_index finds the nearest color in the fixed xterm cube and grayscale ramp. The first
// sixteen colors are theme-dependent.
pub fn ansi256_index(rgb u32) u32 {
	r := int((rgb >> 16) & 255)
	g := int((rgb >> 8) & 255)
	b := int(rgb & 255)
	ri, gi, bi := cube_index(r), cube_index(g), cube_index(b)
	cube_error := square(r - cube_levels[ri]) + square(g - cube_levels[gi]) +
		square(b - cube_levels[bi])
	gray_start := 8
	gray_step := 10
	average := (r + g + b) / 3
	gray_index := math.min(23, math.max(0, (average - gray_start + gray_step / 2) / gray_step))
	gray := gray_start + gray_step * gray_index
	gray_error := square(r - gray) + square(g - gray) + square(b - gray)
	return u32(if gray_error < cube_error { 232 + gray_index } else { 16 + 36 * ri + 6 * gi + bi })
}

// write_color appends an ANSI foreground or background escape for packed RGB.
pub fn (depth ColorDepth) write_color(mut out strings.Builder, rgb u32, background bool) {
	color := if depth == .ansi256 { ansi256_index(rgb) } else { rgb }
	write_encoded_color(mut out, color, depth, background)
}

fn write_encoded_color(mut out strings.Builder, color u32, depth ColorDepth, background bool) {
	if depth == .ansi256 {
		out.write_string(if background { '\x1b[48;5;' } else { '\x1b[38;5;' })
		out.write_u_decimal(color)
	} else {
		out.write_string(if background { '\x1b[48;2;' } else { '\x1b[38;2;' })
		out.write_u_decimal((color >> 16) & 255)
		out.write_u8(`;`)
		out.write_u_decimal((color >> 8) & 255)
		out.write_u8(`;`)
		out.write_u_decimal(color & 255)
	}
	out.write_u8(`m`)
}
