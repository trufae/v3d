module stiv

import os
import strings
import v3d

// Braille layout and color split follow radare2's libr/cons/stiv.c (pancake, MIT).
const braille_dots = [u8(1), 8, 2, 16, 4, 32, 64, 128]!
const ascii_ramp = ' `.,-:+*%$#'
const reset = '\x1b[0m'

pub enum Mode {
	braille
	braille_mono
	ascii
}

pub struct Presenter {
pub:
	mode Mode
}

pub fn (mut p Presenter) present(frame &v3d.Frame) ! {
	output := render(frame.rgb(), frame.width, frame.height, p.mode)!
	mut stdout := os.stdout()
	stdout.write_string(output)!
}

// render converts packed RGB8 to terminal text. Braille cells cover 2×4 pixels.
// ASCII cells cover 1×2 pixels. Both modes include a newline after each row.
pub fn render(rgb []u8, width int, height int, mode Mode) !string {
	if width <= 0 || height <= 0 || height > rgb.len / 3 / width
		|| width * height * 3 != rgb.len {
		return error('RGB data must contain three bytes per pixel')
	}
	if mode == .ascii {
		return render_ascii(rgb, width, height)
	}
	return render_braille(rgb, width, height, mode == .braille)
}

fn render_ascii(rgb []u8, width int, height int) string {
	mut out := strings.new_builder((width + 1) * ((height + 1) / 2))
	for y := 0; y < height; y += 2 {
		bottom := if y + 1 < height { y + 1 } else { y }
		for x in 0 .. width {
			top_rgb := pixel(rgb, width, x, y)
			bottom_rgb := pixel(rgb, width, x, bottom)
			mut sum := 0
			for c in 0 .. 3 {
				sum += int(top_rgb[c]) + int(bottom_rgb[c])
			}
			idx := sum / (6 * (255 / ascii_ramp.len))
			out.write_u8(ascii_ramp[if idx < ascii_ramp.len { idx } else { ascii_ramp.len - 1 }])
		}
		out.write_u8(`\n`)
	}
	return out.str()
}

fn pixel(rgb []u8, width int, x int, y int) [3]u8 {
	i := (y * width + x) * 3
	return [rgb[i], rgb[i + 1], rgb[i + 2]]!
}

fn render_braille(rgb []u8, width int, height int, color bool) string {
	mut out := strings.new_builder((((width + 1) / 2) * 3 + 1) * ((height + 3) / 4))
	if color {
		out.write_string(reset)
	}
	for y := 0; y < height; y += 4 {
		mut previous := [2][3]u8{}
		for x := 0; x < width; x += 2 {
			mut pixels := [8][3]u8{}
			for dy in 0 .. 4 {
				for dx in 0 .. 2 {
					if x + dx < width && y + dy < height {
						pixels[dy * 2 + dx] = pixel(rgb, width, x + dx, y + dy)
					}
				}
			}
			mask := if color {
				dots, colors := color_cell(pixels)
				if x == 0 || colors[1] != previous[1] {
					write_color(mut out, 38, colors[1])
				}
				if x == 0 || colors[0] != previous[0] {
					write_color(mut out, 48, colors[0])
				}
				previous = colors
				dots
			} else {
				mono_cell(pixels)
			}
			out.write_rune(rune(0x2800 + int(mask)))
		}
		if color {
			out.write_string(reset)
		}
		out.write_u8(`\n`)
	}
	return out.str()
}

fn mono_cell(pixels [8][3]u8) u8 {
	mut mask := u8(0)
	for i, rgb in pixels {
		if 3 * int(rgb[0]) + 6 * int(rgb[1]) + int(rgb[2]) >= 1280 {
			mask |= braille_dots[i]
		}
	}
	return mask
}

fn color_cell(pixels [8][3]u8) (u8, [2][3]u8) {
	mut low := [255, 255, 255]!
	mut high := [3]int{}
	for rgb in pixels {
		for c in 0 .. 3 {
			value := int(rgb[c])
			if value < low[c] {
				low[c] = value
			}
			if value > high[c] {
				high[c] = value
			}
		}
	}
	// Split on the widest channel range to keep contrasts between hues.
	mut channel := 0
	for c in 1 .. 3 {
		if high[c] - low[c] > high[channel] - low[channel] {
			channel = c
		}
	}
	midpoint := (low[channel] + high[channel]) / 2
	mut mask := u8(0)
	mut sums := [2][3]int{}
	mut counts := [2]int{}
	for i, rgb in pixels {
		group := int(int(rgb[channel]) > midpoint)
		if group == 1 {
			mask |= braille_dots[i]
		}
		counts[group]++
		for c in 0 .. 3 {
			sums[group][c] += int(rgb[c])
		}
	}
	mut colors := [2][3]u8{}
	for i, count in counts {
		if count > 0 {
			for c in 0 .. 3 {
				colors[i][c] = u8(sums[i][c] / count)
			}
		}
	}
	return mask, colors
}

fn write_color(mut out strings.Builder, code int, color [3]u8) {
	out.write_string('\x1b[${code};2;${color[0]};${color[1]};${color[2]}m')
}
