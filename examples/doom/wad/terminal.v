module main

import examples.termkeys
import math
import term
import term.ui as tui
import time
import v3d.stiv

// Two rows above the viewport hold the HUD and the controls.
const hud_rows = 2
const terminal_max_width = 400

// HeldKey remembers when a key was last seen and whether the terminal repeated it.
struct HeldKey {
	code u8
	look bool
mut:
	last     u64
	repeated bool
}

struct TerminalViewer {
mut:
	renderer   DoomRenderer
	terminal   &tui.Context = unsafe { nil }
	screen     stiv.Screen
	mode       stiv.Mode       = .blocks
	depth      stiv.ColorDepth = .truecolor
	modes      []stiv.Mode     = [.blocks, .braille, .ascii_background]
	mode_index int
	held       map[tui.KeyCode]HeldKey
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
	quit, presses := viewer.keys.event(event, mut viewer.terminal)
	if quit || (event.typ == .key_down && event.modifiers.has(.ctrl) && event.code in [
		.q,
		.x,
	]) {
		terminal_cleanup(data)
		exit(0)
	}
	if event.utf8 == '\x1b[O' {
		for key in viewer.held.keys() {
			viewer.release_key(key)
		}
		viewer.renderer.clear_input()
	}
	if event.typ == .key_up {
		viewer.release_key(event.code)
	}
	now := time.sys_mono_now()
	viewer.release_stale_keys(now)
	for key in presses {
		if key == .comma || (key == .escape && viewer.menu.open) {
			if key !in viewer.held {
				viewer.toggle_menu()
				viewer.held[key] = HeldKey{ last: now }
			} else {
				viewer.remember_repeat(key, now)
			}
			continue
		}
		if viewer.menu.open {
			if key !in viewer.held {
				if viewer.menu.key(key) {
					viewer.renderer.settings.toggle(viewer.menu.selection)
					viewer.renderer.refresh()
				}
				viewer.held[key] = HeldKey{ last: now }
			} else {
				viewer.remember_repeat(key, now)
			}
			continue
		}
		if key == .m && key !in viewer.held && !event.modifiers.has(.shift) {
			viewer.mode_index = (viewer.mode_index + 1) % viewer.modes.len
			viewer.mode = viewer.modes[viewer.mode_index]
			viewer.screen.invalidate()
			viewer.layout = true
		}
		viewer.hold_key(key, now)
	}
}

fn (mut viewer TerminalViewer) toggle_menu() {
	for key in viewer.held.keys() {
		held := viewer.held[key]
		viewer.release_key(key)
		viewer.held[key] = HeldKey{ ...held, code: 0, look: false }
	}
	viewer.renderer.clear_input()
	viewer.menu.toggle()
	viewer.hud_rows = if viewer.menu.open { hud_rows + settings_rows + 2 } else { hud_rows }
	viewer.screen.invalidate()
	viewer.layout = true
}

fn doom_key_code(code tui.KeyCode) u8 {
	value := int(code)
	match code {
		.up { return C.KEY_UPARROW }
		.down { return C.KEY_DOWNARROW }
		.left { return C.KEY_LEFTARROW }
		.right { return C.KEY_RIGHTARROW }
		.enter { return C.KEY_ENTER }
		.escape { return C.KEY_ESCAPE }
		.tab { return C.KEY_TAB }
		.backspace { return C.KEY_BACKSPACE }
		.space { return C.KEY_USE }
		.f { return C.KEY_FIRE }
		.r { return C.KEY_RSHIFT }
		.minus { return C.KEY_MINUS }
		.equal, .plus { return C.KEY_EQUALS }
		// WASD mirrors the arrow keys so either hand position works.
		.w { return C.KEY_UPARROW }
		.s { return C.KEY_DOWNARROW }
		.a { return C.KEY_LEFTARROW }
		.d { return C.KEY_RIGHTARROW }
		.q { return C.KEY_STRAFE_L }
		.e { return C.KEY_STRAFE_R }
		.f1 { return C.KEY_F1 }
		.f2 { return C.KEY_F2 }
		.f3 { return C.KEY_F3 }
		.f4 { return C.KEY_F4 }
		.f5 { return C.KEY_F5 }
		.f6 { return C.KEY_F6 }
		.f7 { return C.KEY_F7 }
		.f8 { return C.KEY_F8 }
		.f9 { return C.KEY_F9 }
		.f10 { return C.KEY_F10 }
		else {}
	}
	if value >= int(tui.KeyCode.a) && value <= int(tui.KeyCode.z) {
		return u8(value)
	}
	if value >= int(tui.KeyCode._0) && value <= int(tui.KeyCode._9) {
		return u8(value)
	}
	return 0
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

	viewer.release_stale_keys(now)
	just_cleared := viewer.layout
	if !viewer.menu.paused {
		if !viewer.menu.open {
			// Terminals without key releases can only infer a hold from repeats.
			up := viewer.held[.k] or { HeldKey{} }
			down := viewer.held[.j] or { HeldKey{} }
			releases := viewer.keys.reports_releases()
			viewer.renderer.look(0, look_step * f32(int(up.look && (releases || up.repeated)) -
				int(down.look && (releases || down.repeated))))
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

// Keep physical keys separate so releasing W cannot release a held Up arrow.
fn (mut viewer TerminalViewer) hold_key(key tui.KeyCode, now u64) {
	if viewer.remember_repeat(key, now) {
		return
	}
	match key {
		.space { viewer.renderer.request_jump() }
		.j, .k { viewer.renderer.look(0, if key == .k { look_step } else { -look_step }) }
		.u { viewer.renderer.set_pitch(0) }
		else {}
	}
	code := if key in [.m, .j, .k, .u] { u8(0) } else { doom_key_code(key) }
	if code != 0 && !viewer.code_held(code) {
		push_doom_key(code, true)
	}
	viewer.held[key] = HeldKey{ code: code, look: key in [.j, .k], last: now }
}

fn (mut viewer TerminalViewer) remember_repeat(key tui.KeyCode, now u64) bool {
	if mut held := viewer.held[key] {
		held.last = now
		held.repeated = true
		viewer.held[key] = held
		return true
	}
	return false
}

fn (viewer &TerminalViewer) code_held(code u8) bool {
	for _, held in viewer.held {
		if held.code == code {
			return true
		}
	}
	return false
}

fn (mut viewer TerminalViewer) release_key(key tui.KeyCode) {
	held := viewer.held[key] or { return }
	viewer.held.delete(key)
	if held.code != 0 && !viewer.code_held(held.code) {
		push_doom_key(held.code, false)
	}
}

// Legacy terminals report repeats only for the last key. Expire each key on
// its own timer; refreshing every key with every repeat leaves chords stuck.
fn (mut viewer TerminalViewer) release_stale_keys(now u64) {
	if viewer.keys.reports_releases() {
		return
	}
	for key in viewer.held.keys() {
		held := viewer.held[key]
		window := if held.repeated { 150 * time.millisecond } else { 650 * time.millisecond }
		if now - held.last > window {
			viewer.release_key(key)
		}
	}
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
		controls := ', settings  Q/E strafe  J/K look  Space ${space}  WASD move  F fire  R run  Tab map  M cells  Ctrl-C quit'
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
