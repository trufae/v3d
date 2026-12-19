module main

import examples.termkeys
import math
import term
import term.ui as tui
import time
import vit

// Two rows above the viewport hold the HUD and the controls.
const hud_rows = 2
const terminal_max_width = 400

struct TerminalViewer {
mut:
	renderer   DoomRenderer
	terminal   &tui.Context = unsafe { nil }
	screen     vit.Screen
	mode       vit.Mode       = .blocks
	depth      vit.ColorDepth = .truecolor
	modes      []vit.Mode     = [.blocks, .braille, .ascii_background]
	mode_index int
	input      DoomInput
	keys       termkeys.Keys
	menu       DoomMenu
	columns    int
	rows       int
	layout     bool
	fps        int
	frames     int
	fps_since  u64
	hud_rows   int = hud_rows
}

fn play_terminal(mut renderer DoomRenderer) ! {
	mut viewer := &TerminalViewer{
		renderer: renderer
	}
	viewer.terminal = tui.init(
		user_data:        viewer
		init_fn:          terminal_init
		event_fn:         terminal_event
		frame_fn:         terminal_frame
		cleanup_fn:       terminal_cleanup
		frame_rate:       1_000_000
		hide_cursor:      true
		mouse_enabled:    true
		capture_events:   true
		skip_init_checks: true
	)
	viewer.terminal.window_width, viewer.terminal.window_height = term.get_terminal_size()
	viewer.terminal.run()!
}

fn terminal_init(data voidptr) {
	mut viewer := unsafe { &TerminalViewer(data) }
	viewer.layout = true
	viewer.keys.start(mut viewer.terminal)
}

fn terminal_cleanup(data voidptr) {
	mut viewer := unsafe { &TerminalViewer(data) }
	termkeys.stop(mut viewer.terminal)
	viewer.terminal.write('\x1b[0m')
	viewer.terminal.show_cursor()
	viewer.terminal.flush()
}

fn terminal_frame(data voidptr) {
	mut viewer := unsafe { &TerminalViewer(data) }
	viewer.draw() or {
		terminal_cleanup(data)
		eprintln(err)
		exit(1)
	}
}

fn terminal_event(event &tui.Event, data voidptr) {
	mut viewer := unsafe { &TerminalViewer(data) }
	if event.typ == .resized {
		viewer.screen.invalidate()
		viewer.layout = true
		return
	}
	if event.typ in [.mouse_down, .mouse_up, .mouse_drag, .mouse_move] {
		if !viewer.menu.open && (event.button == .left || event.button == .unknown) {
			down := event.typ in [.mouse_down, .mouse_drag] && event.button == .left
			viewer.input.mouse(mut viewer.renderer, event.x, event.y, down, event.typ == .mouse_drag)
		}
		return
	}
	quit, presses := viewer.keys.event(event, mut viewer.terminal)
	if quit || (event.typ == .key_down && event.modifiers.has(.ctrl) && event.code in [
		.q,
		.x,
	]) {
		terminal_cleanup(data)
		exit(0)
	}
	if event.utf8 == '\x1b[O' {
		viewer.input.clear(mut viewer.renderer)
	}
	if event.typ == .key_up {
		viewer.input.release_key(event.code)
	}
	now := time.sys_mono_now()
	viewer.input.release_stale_keys(now, viewer.keys.reports_releases())
	for key in presses {
		if key == .comma || (key == .escape && viewer.menu.open) {
			if key !in viewer.input.held {
				viewer.toggle_menu()
				viewer.input.held[key] = HeldKey{ last: now }
			} else {
				viewer.input.remember_repeat(key, now)
			}
			continue
		}
		if viewer.menu.open {
			if key !in viewer.input.held {
				if viewer.menu.key(key) {
					viewer.renderer.settings.toggle(viewer.menu.selection)
					viewer.renderer.refresh()
				}
				viewer.input.held[key] = HeldKey{ last: now }
			} else {
				viewer.input.remember_repeat(key, now)
			}
			continue
		}
		if key == .m && key !in viewer.input.held && !event.modifiers.has(.shift) {
			viewer.mode_index = (viewer.mode_index + 1) % viewer.modes.len
			viewer.mode = viewer.modes[viewer.mode_index]
			viewer.screen.invalidate()
			viewer.layout = true
		}
		viewer.input.hold_key(mut viewer.renderer, key, now)
	}
}

fn (mut viewer TerminalViewer) toggle_menu() {
	viewer.input.suppress(mut viewer.renderer)
	viewer.menu.toggle()
	viewer.hud_rows = if viewer.menu.open { hud_rows + settings_rows + 2 } else { hud_rows }
	viewer.screen.invalidate()
	viewer.layout = true
}

// frame_size fits a 4:3 image into the terminal's pixel grid.
fn (viewer &TerminalViewer) frame_size(columns int, rows int) (int, int) {
	cell_width := viewer.mode.cell_width()
	cell_height := cell_width * 2
	view_rows := rows - viewer.hud_rows
	if view_rows < 2 || columns < 8 {
		return 0, 0
	}
	grid_width := columns * cell_width
	grid_height := view_rows * cell_height
	mut width := math.min(grid_width, int(f32(grid_height) * 4.0 / 3.0))
	width = math.min(width, terminal_max_width)
	mut height := width * 3 / 4
	if height > grid_height {
		height = grid_height
		width = height * 4 / 3
	}
	return math.max(1, width), math.max(1, height)
}

fn (mut viewer TerminalViewer) draw() ! {
	now := time.sys_mono_now()
	columns, rows := viewer.terminal.window_width, viewer.terminal.window_height
	if columns != viewer.columns || rows != viewer.rows {
		viewer.columns, viewer.rows = columns, rows
		viewer.screen.invalidate()
		viewer.layout = true
	}
	width, height := viewer.frame_size(columns, rows)
	if width == 0 && !viewer.menu.open {
		time.sleep(20 * time.millisecond)
		return
	}

	viewer.input.release_stale_keys(now, viewer.keys.reports_releases())
	just_cleared := viewer.layout
	if !viewer.menu.paused {
		if !viewer.menu.open {
			viewer.input.look(mut viewer.renderer, viewer.keys.reports_releases())
		}
		viewer.renderer.tick()
	}
	if viewer.layout {
		viewer.renderer.refresh()
		viewer.layout = false
	}
	mut patch := ''
	if width > 0 {
		viewer.renderer.resize(width, height)!
		if viewer.renderer.render()! {
			patch = viewer.screen.update_at(viewer.renderer.frame.rgb(), width, height, width,
				height, viewer.mode, viewer.hud_rows,
				color_depth: viewer.depth
			)!
			viewer.frames++
		}
	}
	if viewer.fps_since == 0 {
		viewer.fps_since = now
	} else if now - viewer.fps_since >= u64(time.second) {
		viewer.fps = int(math.round(f64(viewer.frames) * 1e9 / f64(now - viewer.fps_since)))
		viewer.frames = 0
		viewer.fps_since = now
	}

	viewer.terminal.write('\x1b[?2026h')
	if just_cleared {
		viewer.terminal.write('\x1b[2J')
	}
	if patch != '' {
		viewer.terminal.write(patch)
	}
	viewer.write_hud(columns)
	if viewer.menu.open {
		viewer.write_settings(columns, rows)
		if viewer.menu.paused {
			time.sleep(20 * time.millisecond)
		}
	}
	// Park the cursor outside the viewport before presenting the patch.
	viewer.terminal.set_cursor_position(columns, rows)
	viewer.terminal.write('\x1b[?2026l')
	viewer.terminal.flush()
}

fn (mut viewer TerminalViewer) write_hud(columns int) {
	mut info := [13]i32{}
	C.v3d_doom_hud(&info[0])
	mut keys := ''
	for index in 0 .. 6 {
		if info[7 + index] != 0 {
			keys += '${index + 1}'
		}
	}
	mut status := '${current_map_name()}  HP ${info[0]}  AR ${info[1]}  W${info[2] + 1}  AMMO ${info[3]}/${info[4]}/${info[5]}/${info[6]}  KEYS ${if keys == '' {
		'-'
	} else {
		keys
	}}'
	status += '  ${viewer.fps}fps  ${viewer.renderer.triangles}tris  ${viewer.renderer.view.x:.0f},${viewer.renderer.view.y:.0f}'
	viewer.write_line(1, status, columns)
	if !viewer.menu.open {
		space := if viewer.renderer.settings.jump { 'use/jump' } else { 'use' }
		controls := 'P/click fire  WASD move  Q/E strafe  J/K look  Space ${space}  , settings  R run  Tab map  M cells  Ctrl-C quit'
		viewer.write_line(2, controls, columns)
	}
}

fn (mut viewer TerminalViewer) write_settings(columns int, rows int) {
	viewer.write_line(2, 'Settings  J/K or arrows  Enter or Space to change  ,/Esc to close', columns)
	// Keep the selected row visible even when the terminal is short.
	visible := math.min(settings_rows, math.max(0, rows - 2))
	first := math.max(0, viewer.menu.selection - visible + 1)
	for slot in 0 .. visible {
		i := first + slot
		marker := if i == viewer.menu.selection { '> ' } else { '  ' }
		viewer.write_line(3 + slot, marker + viewer.renderer.settings.line(i), columns)
	}
}

fn (mut viewer TerminalViewer) write_line(row int, text string, columns int) {
	viewer.terminal.set_cursor_position(1, row)
	limit := math.min(columns - 1, text.len)
	viewer.terminal.write(text[..math.max(0, limit)])
	viewer.terminal.write('\x1b[K')
}
