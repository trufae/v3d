module main

import examples.stivsettings
import examples.termkeys
import math
import os
import strings
import term
import term.ui as tui
import time
import v3d.stiv

const terminal_settings_keys = [tui.KeyCode._1, ._2, ._3, ._4, ._5, ._7, ._8, ._9, ._0]
const terminal_controls = 'S/J climb  W/K dive  A/D turn  H/L bank  F/P fire  +/- speed  Space boost  , graphics  Q quit'

struct TerminalFlight {
mut:
	game      &Flight
	terminal  &tui.Context = unsafe { nil }
	screen    stiv.Screen
	columns   int
	rows      int
	selection int
}

fn run_terminal_flight() ! {
	if os.is_atty(0) <= 0 || os.is_atty(1) <= 0 || os.getenv('TERM') == 'dumb' {
		return error('Flight requires an interactive terminal on stdin and stdout.')
	}
	mut flight := &TerminalFlight{ game: new_flight(fresh_seed()!)! }
	flight.terminal = tui.init(
		user_data:        flight
		init_fn:          terminal_start
		frame_fn:         terminal_draw
		event_fn:         terminal_event
		cleanup_fn:       terminal_cleanup
		frame_rate:       1_000_000
		window_title:     'V3D Flight'
		hide_cursor:      true
		capture_events:   true
		mouse_enabled:    true
		skip_init_checks: true
	)
	flight.terminal.window_width, flight.terminal.window_height = term.get_terminal_size()
	flight.terminal.run()!
}

fn terminal_start(data voidptr) {
	mut flight := unsafe { &TerminalFlight(data) }
	flight.game.keys.start(mut flight.terminal)
	flight.game.last_tick = time.sys_mono_now()
}

fn terminal_cleanup(data voidptr) {
	mut flight := unsafe { &TerminalFlight(data) }
	termkeys.stop(mut flight.terminal)
}

fn terminal_event(event &tui.Event, data voidptr) {
	mut flight := unsafe { &TerminalFlight(data) }
	if event.typ == .mouse_scroll {
		flight.game.scroll(event)
		return
	}
	quit, presses := flight.game.keys.event(event, mut flight.terminal)
	if quit {
		terminal_cleanup(data)
		exit(0)
	}
	now := time.sys_mono_now()
	for code in presses {
		if flight.game.menu_open {
			if selection := flight.game.settings_key(settings_direction(code), flight.selection,
				terminal_settings_keys) {
				flight.selection = selection
				continue
			}
		}
		if flight.game.key_down(code, now) or {
			terminal_cleanup(data)
			eprintln(err)
			exit(1)
		} {
			terminal_cleanup(data)
			exit(0)
		}
	}
}

fn (mut flight Flight) scroll(event &tui.Event) {
	flight.turn_with_wheel(wheel_direction(event))
}

fn wheel_direction(event &tui.Event) tui.Direction {
	mut direction := event.direction
	// V 0.5.2 reports SGR horizontal wheel events as vertical. Read the raw button.
	if event.utf8.starts_with('\x1b[<') {
		button := event.utf8[3..].all_before(';').int()
		direction = match button & 3 {
			0 { tui.Direction.up }
			1 { tui.Direction.down }
			2 { tui.Direction.left }
			else { tui.Direction.right }
		}
	}
	if event.modifiers.has(.shift) && direction in [.up, .down] {
		return if direction == .up { .left } else { .right }
	}
	// Turn in the direction of the swipe for horizontal terminal scrolling.
	return match direction {
		.left { .right }
		.right { .left }
		else { direction }
	}
}

fn terminal_draw(data voidptr) {
	mut flight := unsafe { &TerminalFlight(data) }
	flight.draw() or {
		terminal_cleanup(data)
		eprintln(err)
		exit(1)
	}
}

fn (mut flight TerminalFlight) draw() ! {
	now := time.sys_mono_now()
	if !flight.game.settings.frame_due(now) {
		return
	}
	if !flight.game.menu_open {
		flight.game.advance(now)
	}
	columns := math.min(flight.terminal.window_width - 1, 240)
	total_rows := flight.terminal.window_height
	if columns < 1 || total_rows < 1 {
		time.sleep(10 * time.millisecond)
		return
	}
	rows := flight.game.terminal_scene_rows(total_rows)
	resized := columns != flight.columns || rows != flight.rows
	if resized {
		flight.screen.invalidate()
		flight.columns, flight.rows = columns, rows
	}
	patch := flight.draw_scene(now)!
	flight.terminal.write('\x1b[?2026h')
	if resized {
		flight.terminal.write('\x1b[2J')
	}
	flight.terminal.write(patch)
	flight.status_line(1, flight.game.terminal_hud(flight.columns))
	flight.write_minimap()
	flight.write_footer(total_rows)
	flight.terminal.write('\x1b[?2026l')
	flight.terminal.flush()
}

fn (mut flight TerminalFlight) draw_scene(now u64) !string {
	if flight.rows < 1 {
		return ''
	}
	mode := flight.game.settings.mode()
	width, height := flight.game.render_terminal_scene(flight.columns, flight.rows, mode, now)!
	return flight.screen.update_at(flight.game.pixels, flight.game.frame.width, flight.game.frame.height, width,
		height, mode, 1)
}

fn (flight &Flight) terminal_scene_rows(total_rows int) int {
	footer := if flight.menu_open { stivsettings.menu_rows } else { 2 }
	return math.min(math.max(total_rows - footer - 1, 0), 100)
}

fn (mut flight Flight) render_terminal_scene(columns int, rows int, mode stiv.Mode, now u64) !(int, int) {
	cell_width := if mode.is_ascii() { 1 } else { 2 }
	width, height := columns * cell_width, rows * cell_width * 2
	cap := math.max(1.0, math.max(f64(width) / 320, f64(height) / 200))
	scale := f64(flight.settings.scale()) / (100 * cap)
	flight.render_at(math.max(1, int(width * scale)), math.max(1, int(height * scale)), now)!
	return width, height
}

fn (flight &Flight) terminal_hud(columns int) string {
	combat := &flight.combat
	bar := if columns >= 70 {
		' [' + '#'.repeat(combat.shield) + '-'.repeat(full_shield - combat.shield) + ']'
	} else {
		''
	}
	line := flight.hud_text(false).replace_once('  Gas', bar + '  Gas')
	return if line.len <= columns { line } else { flight.hud_text(true) }
}

fn (mut flight TerminalFlight) write_footer(total_rows int) {
	first := flight.rows + 2
	for i, line in flight.game.terminal_footer(flight.selection) {
		if first + i > total_rows { break }
		flight.status_line(first + i, line)
	}
}

fn (flight &Flight) terminal_footer(selection int) []string {
	if flight.menu_open {
		mut lines := ['Graphics  Up/Down  F to change  ,/Esc to close']
		for i, line in flight.settings.lines() {
			marker := if i == selection { '> ' } else { '  ' }
			lines << marker + line
		}
		return lines
	}
	if flight.combat.lives == 0 {
		return [flight.game_over_text(), '']
	}
	return [flight.status_text(), terminal_controls]
}

fn (mut flight TerminalFlight) status_line(row int, text string) {
	flight.terminal.set_cursor_position(1, row)
	flight.terminal.write(text[..math.min(text.len, flight.columns)])
	flight.terminal.write('\x1b[K')
}

fn (mut flight TerminalFlight) write_minimap() {
	if flight.rows < minimap_height || flight.columns < minimap_width + 18 {
		return
	}
	cells := flight.game.minimap_cells(flight.game.settings.mode())
	column := flight.columns - minimap_width + 1
	for row in 0 .. minimap_height {
		mut line := strings.new_builder(minimap_width * 28)
		for cell in cells[row * minimap_width..(row + 1) * minimap_width] {
			if fg := cell.fg {
				write_minimap_color(mut line, '\x1b[38;2;', fg)
			}
			if bg := cell.bg {
				write_minimap_color(mut line, '\x1b[48;2;', bg)
			}
			line.write_u8(u8(cell.glyph))
			if cell.fg != none || cell.bg != none {
				line.write_string('\x1b[0m')
			}
		}
		flight.terminal.set_cursor_position(column, row + 2)
		flight.terminal.write(line.str())
	}
}

fn write_minimap_color(mut line strings.Builder, prefix string, rgb u32) {
	line.write_string(prefix)
	line.write_u_decimal(rgb >> 16)
	line.write_u8(`;`)
	line.write_u_decimal((rgb >> 8) & 255)
	line.write_u8(`;`)
	line.write_u_decimal(rgb & 255)
	line.write_u8(`m`)
}

fn (flight &Flight) minimap_cells(mode stiv.Mode) []stiv.RasterCell {
	background := mode in [.braille, .ascii_background]
	mut cells := []stiv.RasterCell{cap: minimap_width * minimap_height}
	for i, glyph in flight.minimap() {
		if glyph != ` ` {
			cells << if background {
				stiv.RasterCell{ glyph: rune(glyph), fg: u32(0xecf6ff), bg: u32(0x182634) }
			} else {
				stiv.RasterCell{ glyph: rune(glyph) }
			}
			continue
		}
		tile := flight.minimap_tile(f32(i % minimap_width), f32(i / minimap_width))
		cells << match mode {
			.braille, .ascii_background { stiv.RasterCell{ glyph: ` `, bg: tile.rgb } }
			.braille_foreground, .ascii_color {
				stiv.RasterCell{ glyph: rune(tile.glyph), fg: tile.rgb }
			}
			.ascii, .braille_mono { stiv.RasterCell{ glyph: rune(tile.glyph) } }
		}
	}
	return cells
}
