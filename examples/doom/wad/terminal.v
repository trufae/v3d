module main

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
	// held tracks keys the terminal reported, with the time of the last repeat.
	held map[int]HeldKey
	// releases is set once the terminal reports key-up, which makes holds exact.
	releases  bool
	columns   int
	rows      int
	layout    bool
	fps       int
	frames    int
	fps_since u64
	hud_rows  int = hud_rows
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
}

fn terminal_cleanup(data voidptr) {
	mut viewer := unsafe { &TerminalViewer(data) }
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
	match event.typ {
		.key_down, .key_up {
			down := event.typ == .key_down
			if down && event.modifiers.has(.ctrl)
				&& (event.code == .c || event.code == .q || event.code == .x) {
				terminal_cleanup(data)
				exit(0)
			}
			if down && event.code == .m && int(event.modifiers) == 0 {
				viewer.mode_index = (viewer.mode_index + 1) % viewer.modes.len
				viewer.mode = viewer.modes[viewer.mode_index]
				viewer.screen.invalidate()
				viewer.layout = true
			}
			if !down {
				// A real release arrives with the kitty keyboard protocol.
				viewer.releases = true
			}
			code := doom_key_code(event.code)
			if code != 0 {
				viewer.hold_key(code, down)
			}
		}
		.resized {
			viewer.screen.invalidate()
			viewer.layout = true
		}
		else {}
	}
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
		// WASD mirrors the arrow keys so either hand position works.
		.w { return C.KEY_UPARROW }
		.s { return C.KEY_DOWNARROW }
		.a { return C.KEY_LEFTARROW }
		.d { return C.KEY_RIGHTARROW }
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
		return u8(value - 32)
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
	if width == 0 {
		time.sleep(20 * time.millisecond)
		return
	}

	viewer.release_stale_keys(now)
	just_cleared := viewer.layout
	// The engine runs one tic per frame and paces itself to 35 Hz.
	C.doomgeneric_Tick()
	if viewer.layout {
		viewer.renderer.refresh()
		viewer.layout = false
	}
	viewer.renderer.resize(width, height)!
	mut patch := ''
	if viewer.renderer.render()! {
		patch = viewer.screen.update_at(viewer.renderer.frame.rgb(), width, height, width, height,
			viewer.mode, viewer.hud_rows,
			color_depth: viewer.depth
		)!
		viewer.frames++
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
	// Park the cursor outside the viewport before presenting the patch.
	viewer.terminal.set_cursor_position(columns, rows)
	viewer.terminal.write('\x1b[?2026l')
	viewer.terminal.flush()
}

// hold_key tracks a key across terminals that only repeat keys, never release
// them. Any key activity refreshes every hold, so chords such as forward and
// turn stay down together even though the terminal repeats only the last key.
fn (mut viewer TerminalViewer) hold_key(code u8, down bool) {
	now := time.sys_mono_now()
	if !down {
		if int(code) in viewer.held {
			push_doom_key(code, false)
			viewer.held.delete(int(code))
		}
		return
	}
	if int(code) in viewer.held {
		existing := viewer.held[int(code)]
		viewer.held[int(code)] = HeldKey{
			last:     now
			repeated: true
		}
		if existing.last == 0 {
			push_doom_key(code, true)
		}
	} else {
		push_doom_key(code, true)
		viewer.held[int(code)] = HeldKey{
			last: now
		}
	}
	for other, held in viewer.held {
		if other == int(code) {
			continue
		}
		viewer.held[other] = HeldKey{
			last:     now
			repeated: held.repeated
		}
	}
}

// release_stale_keys ends holds the terminal stopped reporting. The first hold
// allows for the terminal's repeat delay; repeats then use a shorter window.
fn (mut viewer TerminalViewer) release_stale_keys(now u64) {
	if viewer.releases {
		return
	}
	mut stale := []int{}
	for code, held in viewer.held {
		window := if held.repeated { 300 * time.millisecond } else { 800 * time.millisecond }
		if now - held.last > window {
			stale << code
		}
	}
	for code in stale {
		push_doom_key(u8(code), false)
		viewer.held.delete(code)
	}
}

fn (mut viewer TerminalViewer) write_hud(columns int) {
	mut info := [13]int{}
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
	viewer.write_line(2, 'WASD or arrows move  F fire  Space use  R run  M cells  Ctrl-C quit', columns)
}

fn (mut viewer TerminalViewer) write_line(row int, text string, columns int) {
	viewer.terminal.set_cursor_position(1, row)
	limit := math.min(columns - 1, text.len)
	viewer.terminal.write(text[..math.max(0, limit)])
	viewer.terminal.write('\x1b[K')
}
