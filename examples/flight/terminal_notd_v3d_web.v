module main

import examples.stivsettings
import examples.termkeys
import math
import os
import term
import term.ui as tui
import time
import v3d.stiv

const terminal_settings_keys = [tui.KeyCode._1, ._2, ._3, ._4, ._5, ._7, ._8, ._9, ._0]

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
	footer := if flight.game.menu_open { stivsettings.menu_rows } else { 2 }
	rows := math.min(math.max(total_rows - footer - 1, 0), 100)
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
	flight.write_hud()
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
	cell_width := if mode.is_ascii() { 1 } else { 2 }
	width, height := flight.columns * cell_width, flight.rows * cell_width * 2
	cap := math.max(1.0, math.max(f64(width) / 320, f64(height) / 200))
	scale := f64(flight.game.settings.scale()) / (100 * cap)
	flight.game.render_at(math.max(1, int(width * scale)), math.max(1, int(height * scale)), now)!
	return flight.screen.update_at(flight.game.pixels, flight.game.frame.width, flight.game.frame.height, width,
		height, mode, 1)
}

fn (mut flight TerminalFlight) write_hud() {
	combat := &flight.game.combat
	bar := if flight.columns >= 70 {
		' [' + '#'.repeat(combat.shield) + '-'.repeat(full_shield - combat.shield) + ']'
	} else {
		''
	}
	mut line := flight.game.hud_text(false).replace_once('  Gas', bar + '  Gas')
	if line.len > flight.columns {
		line = flight.game.hud_text(true)
	}
	flight.status_line(1, line)
}

fn (mut flight TerminalFlight) write_footer(total_rows int) {
	first := flight.rows + 2
	if first > total_rows {
		return
	}
	if flight.game.menu_open {
		flight.status_line(first, 'Graphics  Up/Down  F to change  ,/Esc to close')
		lines := flight.game.settings.lines()
		for i in 0 .. math.min(lines.len, total_rows - first) {
			marker := if i == flight.selection { '> ' } else { '  ' }
			flight.status_line(first + i + 1, marker + lines[i])
		}
		return
	}
	if flight.game.combat.lives == 0 {
		flight.status_line(first, flight.game.game_over_text())
		if first < total_rows {
			flight.status_line(first + 1, '')
		}
		return
	}
	flight.status_line(first, flight.game.status_text())
	if first < total_rows {
		flight.status_line(first + 1, 'S/J climb  W/K dive  A/D turn  H/L bank  F/P fire  +/- speed  Space boost  , graphics  Q quit')
	}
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
	cells := flight.game.minimap()
	column := flight.columns - minimap_width + 1
	for row in 0 .. minimap_height {
		flight.terminal.set_cursor_position(column, row + 2)
		flight.terminal.write(cells[row * minimap_width..(row + 1) * minimap_width].bytestr())
	}
}
