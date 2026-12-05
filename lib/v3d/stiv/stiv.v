module stiv

import math
import os
import strings
import v3d

// Braille layout and color split follow radare2's libr/cons/stiv.c (pancake, MIT).
const braille_dots = [u8(1), 8, 2, 16, 4, 32, 64, 128]!
const foreground_thresholds = [16, 144, 208, 80, 48, 176, 240, 112]!
const ascii_ramp = ' `.,-:+*%$#'
const reset = '\x1b[0m'
const max_scaled_dimension = 4096

pub enum Mode {
	braille
	braille_mono
	ascii
	braille_foreground
	ascii_color
	ascii_background
	blocks
	blocks_gray
}

pub fn (mode Mode) is_ascii() bool {
	return mode in [.ascii, .ascii_color, .ascii_background]
}

// cell_width is the number of horizontal pixels in a cell. Its height is twice this value.
pub fn (mode Mode) cell_width() int {
	return if mode in [.braille, .braille_mono, .braille_foreground] { 2 } else { 1 }
}

// ascii_fallback keeps the color treatment when a terminal cannot show Unicode glyphs.
pub fn (mode Mode) ascii_fallback() Mode {
	return match mode {
		.braille, .blocks { .ascii_background }
		.braille_foreground { .ascii_color }
		.braille_mono, .blocks_gray { .ascii }
		else { mode }
	}
}

fn (mode Mode) uses_color() bool {
	return mode !in [.braille_mono, .ascii]
}

fn (mode Mode) uses_background() bool {
	return mode in [.braille, .ascii_background, .blocks, .blocks_gray]
}

pub struct Presenter {
pub:
	mode        Mode
	color_depth ColorDepth
}

pub fn (mut p Presenter) present(frame &v3d.Frame) ! {
	output := render(frame.rgb(), frame.width, frame.height, p.mode, color_depth: p.color_depth)!
	mut stdout := os.stdout()
	stdout.write_string(output)!
}

// render converts packed RGB8 to terminal text. Braille cells cover 2×4 pixels.
// ASCII and half-block cells cover 1×2 pixels. Rows end with a newline.
pub fn render(rgb []u8, width int, height int, mode Mode, options RenderOptions) !string {
	return render_raster(rgb, width, height, width, height, mode, options.color_depth)
}

// render_scaled samples packed RGB8 directly at the output pixel dimensions.
// It uses nearest-neighbor scaling without allocating an upscaled RGB buffer.
pub fn render_scaled(rgb []u8, width int, height int, output_width int, output_height int, mode Mode, options RenderOptions) !string {
	check_scaled_size(output_width, output_height)!
	return render_raster(rgb, width, height, output_width, output_height, mode, options.color_depth)
}

fn check_scaled_size(output_width int, output_height int) ! {
	if output_width < 1 || output_height < 1 || output_width > max_scaled_dimension
		|| output_height > max_scaled_dimension {
		return error('scaled STIV dimensions must be between 1 and ${max_scaled_dimension}')
	}
}

struct Raster {
	rgb           []u8
	source_width  int
	source_height int
	width         int
	height        int
	x_offsets     []int
}

fn new_raster(rgb []u8, source_width int, source_height int, width int, height int) !Raster {
	if source_width <= 0 || source_height <= 0 || source_height > rgb.len / 3 / source_width
		|| source_width * source_height * 3 != rgb.len {
		return error('RGB data must contain three bytes per pixel')
	}
	return Raster{
		rgb:           rgb
		source_width:  source_width
		source_height: source_height
		width:         width
		height:        height
		x_offsets:     if width == source_width {
			[]int{}
		} else {
			[]int{len: width, init: nearest_index(index, source_width, width) * 3}
		}
	}
}

fn render_raster(rgb []u8, source_width int, source_height int, width int, height int, mode Mode, depth ColorDepth) !string {
	raster := new_raster(rgb, source_width, source_height, width, height)!
	columns, rows := raster.cell_grid(mode)
	mut cells := []Cell{len: columns}
	bytes_per_cell := if mode.is_ascii() { 1 } else { 3 }
	mut out := strings.new_builder((columns * bytes_per_cell + 1) * rows)
	if mode.uses_color() {
		out.write_string(reset)
	}
	for row in 0 .. rows {
		raster.fill_row(row, mode, mut cells)
		encode_colors(mut cells, mode, depth)
		write_cells(mut out, cells, mode, depth)
		if mode.uses_color() {
			out.write_string(reset)
		}
		out.write_u8(`\n`)
	}
	return out.str()
}

struct Cell {
	glyph rune
mut:
	// Background and foreground are packed RGB until encoded for ANSI output.
	colors [2]u32
}

// RasterCell is a terminal glyph with optional packed 24-bit colors.
pub struct RasterCell {
pub:
	glyph rune
	fg    ?u32
	bg    ?u32
}

// raster_cells converts an RGB raster to row-major cells without ANSI escapes.
// Braille cells cover 2×4 pixels. ASCII and half-block cells cover 1×2 pixels.
pub fn raster_cells(rgb []u8, width int, height int, mode Mode) ![]RasterCell {
	return raster_cells_at(rgb, width, height, width, height, mode)
}

// raster_cells_scaled samples at the output size without an upscaled RGB buffer.
pub fn raster_cells_scaled(rgb []u8, width int, height int, output_width int, output_height int, mode Mode) ![]RasterCell {
	check_scaled_size(output_width, output_height)!
	return raster_cells_at(rgb, width, height, output_width, output_height, mode)
}

fn raster_cells_at(rgb []u8, width int, height int, output_width int, output_height int, mode Mode) ![]RasterCell {
	raster := new_raster(rgb, width, height, output_width, output_height)!
	columns, rows := raster.cell_grid(mode)
	mut cells := []Cell{len: columns}
	mut result := []RasterCell{cap: columns * rows}
	for row in 0 .. rows {
		raster.fill_row(row, mode, mut cells)
		for cell in cells {
			result << RasterCell{
				glyph: cell.glyph
				fg:    if mode.uses_color() { cell.colors[1] } else { none }
				bg:    if mode.uses_background() { cell.colors[0] } else { none }
			}
		}
	}
	return result
}

fn pack_rgb(rgb [3]u8) u32 {
	return u32(rgb[0]) << 16 | u32(rgb[1]) << 8 | u32(rgb[2])
}

fn (r &Raster) cell_grid(mode Mode) (int, int) {
	width := mode.cell_width()
	height := width * 2
	return (r.width + width - 1) / width, (r.height + height - 1) / height
}

fn (r &Raster) fill_row(row int, mode Mode, mut cells []Cell) {
	match mode {
		.ascii, .ascii_color, .ascii_background { r.fill_ascii_row(row * 2, mode, mut cells) }
		.blocks, .blocks_gray { r.fill_block_row(row * 2, mode == .blocks_gray, mut cells) }
		else { r.fill_braille_row(row * 4, mode, mut cells) }
	}
}

fn nearest_index(at int, source_size int, output_size int) int {
	return int((i64(at) * source_size + source_size / 2) / output_size)
}

fn (r &Raster) row_offset(y int) int {
	row := if r.source_height == r.height { y } else { nearest_index(y, r.source_height, r.height) }
	return row * r.source_width * 3
}

fn (r &Raster) column_offset(x int) int {
	return if r.x_offsets.len == 0 { x * 3 } else { r.x_offsets[x] }
}

fn (r &Raster) fill_ascii_row(y int, mode Mode, mut cells []Cell) {
	top := r.row_offset(y)
	bottom := r.row_offset(math.min(y + 1, r.height - 1))
	color := mode.uses_color()
	background := mode.uses_background()
	for x in 0 .. cells.len {
		column := r.column_offset(x)
		top_rgb := r.pixel(top + column)
		bottom_rgb := r.pixel(bottom + column)
		mut sum := 0
		for c in 0 .. 3 {
			sum += int(top_rgb[c]) + int(bottom_rgb[c])
		}
		idx := math.min(sum / (6 * (255 / ascii_ramp.len)), ascii_ramp.len - 1)
		glyph := ascii_ramp[idx]
		mut colors := [2][3]u8{}
		if color && (background || glyph != ` `) {
			for c in 0 .. 3 {
				colors[1][c] = u8((int(top_rgb[c]) + int(bottom_rgb[c])) / 2)
				if background {
					// Darken the same hue so the foreground glyph remains legible.
					colors[0][c] = colors[1][c] / 2
				}
			}
		}
		cells[x] = Cell{rune(glyph), [pack_rgb(colors[0]), pack_rgb(colors[1])]!}
	}
}

fn (r &Raster) fill_block_row(y int, gray bool, mut cells []Cell) {
	top := r.row_offset(y)
	bottom := r.row_offset(math.min(y + 1, r.height - 1))
	for x in 0 .. cells.len {
		column := r.column_offset(x)
		fg := block_rgb(r.pixel(top + column), gray)
		bg := block_rgb(r.pixel(bottom + column), gray)
		cells[x] = Cell{if fg == bg { ` ` } else { `▀` }, [bg, fg]!}
	}
}

fn block_rgb(rgb [3]u8, gray bool) u32 {
	if gray {
		level := u32((3 * int(rgb[0]) + 6 * int(rgb[1]) + int(rgb[2])) / 10)
		return level * 0x010101
	}
	return pack_rgb(rgb)
}

fn (r &Raster) pixel(at int) [3]u8 {
	return [r.rgb[at], r.rgb[at + 1], r.rgb[at + 2]]!
}

fn (r &Raster) fill_braille_row(y int, mode Mode, mut cells []Cell) {
	rows := math.min(4, r.height - y)
	mut offsets := [4]int{}
	for dy in 0 .. rows {
		offsets[dy] = r.row_offset(y + dy)
	}
	for column in 0 .. cells.len {
		x := column * 2
		left := r.column_offset(x)
		right := if x + 1 < r.width { r.column_offset(x + 1) } else { -1 }
		mut pixels := [8][3]u8{}
		for dy in 0 .. rows {
			pixels[dy * 2] = r.pixel(offsets[dy] + left)
			if right >= 0 {
				pixels[dy * 2 + 1] = r.pixel(offsets[dy] + right)
			}
		}
		cells[column] = match mode {
			.braille { color_cell(pixels) }
			.braille_foreground { foreground_cell(pixels) }
			else { Cell{ glyph: rune(0x2800 + int(mono_cell(pixels))) } }
		}
	}
}

fn encode_colors(mut cells []Cell, mode Mode, depth ColorDepth) {
	if depth != .ansi256 || !mode.uses_color() {
		return
	}
	background := mode.uses_background()
	for mut cell in cells {
		cell.colors[1] = ansi256_index(cell.colors[1])
		if background {
			cell.colors[0] = ansi256_index(cell.colors[0])
		}
	}
}

fn write_cells(mut out strings.Builder, cells []Cell, mode Mode, depth ColorDepth) {
	if mode == .ascii {
		for cell in cells {
			out.write_u8(u8(cell.glyph))
		}
		return
	}
	mut previous := [2]u32{}
	mut color_set := false
	ascii := mode.is_ascii()
	color := mode.uses_color()
	background := mode.uses_background()
	for cell in cells {
		if color && (background || !ascii || cell.glyph != ` `) {
			if !color_set || cell.colors[1] != previous[1] {
				write_encoded_color(mut out, cell.colors[1], depth, false)
			}
			if background && (!color_set || cell.colors[0] != previous[0]) {
				write_encoded_color(mut out, cell.colors[0], depth, true)
			}
			previous = cell.colors
			color_set = true
		}
		if ascii {
			out.write_u8(u8(cell.glyph))
		} else {
			out.write_rune(cell.glyph)
		}
	}
}

fn foreground_cell(pixels [8][3]u8) Cell {
	// Dither brightness into dots so solid colors still have visible foreground.
	mut mask := u8(0)
	mut sums := [3]int{}
	mut count := 0
	for i, rgb in pixels {
		if 3 * int(rgb[0]) + 6 * int(rgb[1]) + int(rgb[2]) >= 10 * foreground_thresholds[i] {
			mask |= braille_dots[i]
			count++
			for c in 0 .. 3 {
				sums[c] += rgb[c]
			}
		}
	}
	mut fg := [3]u8{}
	if count > 0 {
		for c in 0 .. 3 {
			fg[c] = u8(sums[c] / count)
		}
	}
	return Cell{rune(0x2800 + int(mask)), [u32(0), pack_rgb(fg)]!}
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

fn color_cell(pixels [8][3]u8) Cell {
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
	return Cell{rune(0x2800 + int(mask)), [pack_rgb(colors[0]), pack_rgb(colors[1])]!}
}
