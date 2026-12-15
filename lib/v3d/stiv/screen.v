module stiv

import strings
import v3d

// Screen tracks the terminal cells previously drawn in a viewport.
pub struct Screen {
mut:
	columns       int
	rows          int
	column_offset int
	row_offset    int
	mode          Mode
	depth         ColorDepth
	valid         bool
	previous      []Cell
	row           []Cell
	output        strings.Builder
}

// invalidate forces a complete repaint after the terminal is cleared.
pub fn (mut s Screen) invalidate() {
	s.valid = false
}

pub fn (s &Screen) line_count() int {
	return s.rows
}

// update returns one ANSI patch at the given output dimensions. Clear the old
// viewport if changing its size. An unchanged frame returns an empty string.
pub fn (mut s Screen) update(rgb []u8, width int, height int, output_width int, output_height int, mode Mode, options RenderOptions) !string {
	return s.update_at(rgb, width, height, output_width, output_height, mode, 0, options)
}

// update_at reserves row_offset lines above the image for caller-drawn text.
pub fn (mut s Screen) update_at(rgb []u8, width int, height int, output_width int, output_height int, mode Mode, row_offset int, options RenderOptions) !string {
	return s.patch(rgb, width, height, output_width, output_height, mode, 0, row_offset, options)
}

// update_frame draws a frame in a terminal viewport. Clear the old area when moving or resizing it.
pub fn (mut s Screen) update_frame(frame &v3d.Frame, area Viewport, mode Mode, options RenderOptions) !string {
	scale := mode.cell_width()
	if area.columns < 1 || area.columns > max_scaled_dimension / scale || area.rows < 1
		|| area.rows > max_scaled_dimension / (2 * scale) {
		return error('STIV viewport size is out of range')
	}
	return s.patch(frame.rgb(), frame.width, frame.height, area.columns * scale, area.rows * 2 * scale,
		mode, area.left, area.top, options)
}

fn (mut s Screen) patch(rgb []u8, width int, height int, output_width int, output_height int, mode Mode, column_offset int, row_offset int, options RenderOptions) !string {
	if column_offset < 0 || column_offset > max_scaled_dimension {
		return error('STIV column offset is out of range')
	}
	if row_offset < 0 || row_offset > max_scaled_dimension {
		return error('STIV row offset is out of range')
	}
	check_scaled_size(output_width, output_height)!
	raster := new_raster(rgb, width, height, output_width, output_height)!
	columns, rows := raster.cell_grid(mode)
	if s.columns != columns || s.rows != rows {
		s.row = []Cell{len: columns}
		s.previous = []Cell{len: columns * rows}
		s.columns, s.rows = columns, rows
		s.valid = false
	}
	depth := options.color_depth
	redraw := !s.valid || mode != s.mode || s.row_offset != row_offset || s.column_offset != column_offset
		|| (mode.uses_color() && depth != s.depth)
	s.row_offset, s.depth = row_offset, depth
	s.column_offset = column_offset
	// Keep short gaps in the span when a new cursor and color sequence costs more.
	gap := match mode {
		.ascii { 10 }
		.ascii_color { 28 }
		.ascii_background { 45 }
		.braille_mono { 4 }
		.braille_foreground { 10 }
		.braille, .blocks, .blocks_gray { 16 }
	}
	for row in 0 .. rows {
		raster.fill_row(row, mode, mut s.row)
		options.prepare_row(row, mode, mut s.row)
		base := row * columns
		mut first := columns
		mut end := 0
		for column, cell in s.row {
			if redraw || cell != s.previous[base + column] {
				if first == columns || column - end >= gap {
					s.write_span(row, first, end, mode)
					first = column
				}
				end = column + 1
				s.previous[base + column] = cell
			}
		}
		s.write_span(row, first, end, mode)
	}
	s.mode = mode
	s.valid = true
	if s.output.len == 0 {
		return ''
	}
	if mode.uses_color() {
		s.output.write_string(reset)
	}
	return s.output.str()
}

fn (mut s Screen) write_span(row int, first int, end int, mode Mode) {
	if first >= end {
		return
	}
	s.output.write_string('\x1b[')
	s.output.write_u_decimal(u64(row + 1 + s.row_offset))
	s.output.write_u8(`;`)
	s.output.write_u_decimal(u64(first + 1 + s.column_offset))
	s.output.write_u8(`H`)
	write_cells(mut s.output, s.row[first..end], mode, s.depth)
}
