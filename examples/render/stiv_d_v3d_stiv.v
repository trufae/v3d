module main

import examples.demo
import examples.stivsettings
import examples.termkeys
import math
import term
import term.ui as tui
import time
import v3d
import v3d.stiv

const stiv_controls = 'Space jump  T animate  , options  Esc quit  W/S move  Arrows look'
const stiv_input_wait = 10 * time.millisecond

struct StivViewer {
mut:
	terminal        &tui.Context = unsafe { nil }
	settings        stivsettings.Settings
	frame           v3d.Frame
	screen          stiv.Screen
	input           termkeys.Keys
	scene           v3d.Scene
	camera          v3d.Camera
	jump            demo.CameraJump
	clip_time       f64
	playing         bool = true
	dirty           bool = true
	menu_open       bool
	layout_dirty    bool
	footer_dirty    bool
	clock           time.StopWatch
	fps_since       u64
	rendered_frames int
	fps             int
	columns         int
	rows            int
}

fn run_stiv_viewer(mode stiv.Mode, depth stiv.ColorDepth, seconds f64) ! {
	mut viewer := &StivViewer{
		settings:  stivsettings.from_mode(mode, depth)
		scene:     demo.scene()!
		camera:    demo.camera()
		clip_time: seconds
		clock:     time.new_stopwatch()
	}
	viewer.scene.animate(seconds)
	viewer.terminal = tui.init(
		user_data:        viewer
		init_fn:          stiv_init
		event_fn:         stiv_event
		frame_fn:         stiv_draw
		// The viewer paces rendering and sleeps while it waits for the next frame.
		frame_rate:       1_000_000
		cleanup_fn:       stiv_cleanup
		hide_cursor:      true
		capture_events:   true
		skip_init_checks: true
	)
	viewer.terminal.window_width, viewer.terminal.window_height = term.get_terminal_size()
	viewer.terminal.run()!
}

fn (mut viewer StivViewer) key_down(code tui.KeyCode, now u64) {
	if code in stiv_movement_keys {
		if !viewer.menu_open && viewer.input.down(code, now) {
			viewer.input.tap(code)
		}
		return
	}
	if code !in [.comma, .escape, .space, .t, ._0, ._1, ._2, ._3, ._4, ._5, ._6, ._7, ._8, ._9]
		|| !viewer.input.down(code, now) {
		return
	}
	if code == .comma || (code == .escape && viewer.menu_open) {
		viewer.menu_open = !viewer.menu_open
		viewer.layout_dirty = true
		viewer.input.stop_movement(stiv_movement_keys)
		return
	}
	if code == .escape {
		stiv_cleanup(viewer)
		exit(0)
	}
	if viewer.menu_open {
		if !viewer.settings.adjust(code) {
			return
		}
		viewer.footer_dirty = true
		if code == ._0 {
			viewer.fps = 0
			viewer.rendered_frames = 0
			viewer.fps_since = 0
			return
		}
		viewer.layout_dirty = code == ._8 || viewer.layout_dirty
		viewer.dirty = true
		return
	}
	if code == .space {
		viewer.jump.start()
	} else if code == .t {
		viewer.playing = !viewer.playing
		viewer.clock.restart()
	}
}

fn (mut viewer StivViewer) move_camera(dt f32, now u64) {
	keys := &viewer.input
	strafe := int(keys.active(.e, now)) - int(keys.active(.q, now))
	rise := int(keys.active(.p, now)) - int(keys.active(.n, now))
	forward := int(keys.active(.w, now)) - int(keys.active(.s, now))
	yaw := int(keys.active(.d, now) || keys.active(.right, now)) -
		int(keys.active(.a, now) || keys.active(.left, now))
	pitch := int(keys.active(.k, now) || keys.active(.up, now)) -
		int(keys.active(.j, now) || keys.active(.down, now))
	viewer.input.clear_taps()
	if strafe != 0 || rise != 0 || forward != 0 || yaw != 0 || pitch != 0 {
		demo.move_camera(&viewer.scene, mut viewer.camera, v3d.vec3(strafe, rise, forward), yaw,
			pitch, dt,
			forward_speed: 5.6
			yaw_speed:     1.0
		)
	}
}

fn stiv_draw(data voidptr) {
	mut viewer := unsafe { &StivViewer(data) }
	viewer.draw() or {
		stiv_cleanup(data)
		eprintln(err)
		exit(1)
	}
}

fn (mut viewer StivViewer) draw() ! {
	now := time.sys_mono_now()
	cap := viewer.settings.fps_cap()
	if !viewer.settings.frame_due(now) {
		return
	}
	frame_seconds := viewer.clock.elapsed().seconds()
	dt := f32(math.min(frame_seconds, 0.15))
	viewer.clock.restart()
	columns, rows := viewer.terminal.window_width, viewer.terminal.window_height
	clear := columns != viewer.columns || rows != viewer.rows || viewer.layout_dirty
	viewer.columns, viewer.rows = columns, rows
	if clear {
		viewer.screen.invalidate()
		viewer.dirty = true
		viewer.footer_dirty = true
		viewer.layout_dirty = false
	}
	if columns < 2 || rows < 1 {
		time.sleep(stiv_input_wait)
		return
	}
	before := viewer.camera
	if !viewer.menu_open {
		viewer.move_camera(dt, now)
	}
	viewer.jump.advance(&viewer.scene, mut viewer.camera, dt)
	if viewer.camera != before {
		viewer.dirty = true
	}
	if viewer.playing {
		viewer.clip_time += frame_seconds
		viewer.scene.animate(viewer.clip_time)
		viewer.dirty = true
	}
	footer_rows := if viewer.menu_open { stivsettings.menu_rows } else { 1 }
	raster_scale := viewer.settings.scale()
	has_scene := rows > footer_rows
	render_frame := has_scene && viewer.dirty
	mut patch := ''
	if render_frame {
		mode := viewer.settings.mode()
		width, height := stiv_frame_size(columns, rows - footer_rows, mode)
		raster_width := math.max(1, width * raster_scale / 100)
		raster_height := math.max(1, height * raster_scale / 100)
		viewer.frame.resize(raster_width, raster_height)!
		viewer.frame.render_with_options(&viewer.scene, viewer.camera, viewer.settings.options)!
		if viewer.fps_since == 0 {
			viewer.fps_since = now
		} else {
			viewer.rendered_frames++
		}
		patch = viewer.screen.update(viewer.frame.rgb(), raster_width, raster_height, width,
			height, mode,
			color_depth: viewer.settings.color_depth()
		)!
	}
	viewer.dirty = false
	mut fps_changed := false
	if viewer.fps_since != 0 && now - viewer.fps_since >= u64(time.second) {
		elapsed := time.Duration(i64(now - viewer.fps_since)).seconds()
		fps := int(math.round(viewer.rendered_frames / elapsed))
		fps_changed = fps != viewer.fps
		viewer.fps = fps
		viewer.fps_since = if render_frame || viewer.rendered_frames > 0 { now } else { 0 }
		viewer.rendered_frames = 0
	}
	if patch == '' && !viewer.footer_dirty && !fps_changed {
		if cap == 0 && !render_frame {
			time.sleep(stiv_input_wait)
		}
		return
	}
	viewer.terminal.write('\x1b[?2026h')
	viewer.terminal.hide_cursor()
	if clear {
		viewer.terminal.write('\x1b[2J')
	}
	viewer.terminal.write(patch)
	if viewer.footer_dirty || fps_changed {
		first_line := if has_scene { viewer.screen.line_count() + 1 } else { 1 }
		viewer.write_footer(first_line, viewer.footer_dirty)
		viewer.footer_dirty = false
	}
	// Park the cursor in the unused rightmost column before presenting the patch.
	viewer.terminal.set_cursor_position(columns, rows)
	viewer.terminal.write('\x1b[?2026l')
	viewer.terminal.flush()
}

fn (mut viewer StivViewer) write_footer(first_line int, full bool) {
	if viewer.menu_open {
		viewer.write_line(first_line, '${viewer.fps} FPS  Render options  (, or Esc to close)')
		if !full {
			return
		}
		lines := viewer.settings.lines()
		for i in 0 .. math.min(viewer.rows - first_line, lines.len) {
			viewer.write_line(first_line + i + 1, lines[i])
		}
	} else {
		viewer.write_line(first_line, '${viewer.fps} FPS  ${stiv_controls}')
	}
}

fn (mut viewer StivViewer) write_line(row int, text string) {
	viewer.terminal.set_cursor_position(1, row)
	viewer.terminal.write(text[..math.min(viewer.columns - 1, text.len)])
	viewer.terminal.write('\x1b[K')
}

fn stiv_frame_size(columns int, rows int, mode stiv.Mode) (int, int) {
	cell_width := if mode.is_ascii() { 1 } else { 2 }
	cell_height := cell_width * 2
	width_limit := math.min(demo_width, math.max(1, columns - 1)) * cell_width
	height_limit := math.min(demo_height, math.max(1, rows)) * cell_height
	width := math.min(demo_width, math.min(width_limit, height_limit * demo_width / demo_height))
	return width, math.max(1, width * demo_height / demo_width)
}
