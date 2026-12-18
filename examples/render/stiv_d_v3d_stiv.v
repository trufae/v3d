module main

import examples.demo
import examples.stivsettings
import examples.termkeys
import math
import term
import term.ui as tui
import time
import v3d
import vit

const stiv_controls = 'Space jump  T animate  V stereo  , menu  Esc quit  W/S move  Arrows look'
const stiv_input_wait = 10 * time.millisecond
const stiv_eye_offset = f32(0.1)

struct StivViewer {
mut:
	terminal        &tui.Context = unsafe { nil }
	settings        stivsettings.Settings
	frame           v3d.Frame
	screen          vit.Screen
	input           termkeys.Keys
	scene           v3d.Scene
	camera          v3d.Camera
	jump            demo.CameraJump
	clip_time       f64
	playing         bool = true
	stereo          bool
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

fn new_stiv_viewer(mode vit.Mode, depth vit.ColorDepth, seconds f64, stereo bool) !&StivViewer {
	mut viewer := &StivViewer{
		settings:  stivsettings.from_mode(mode, depth)
		scene:     demo.scene()!
		camera:    demo.camera()
		clip_time: seconds
		stereo:    stereo
		clock:     time.new_stopwatch()
	}
	viewer.scene.animate(seconds)
	return viewer
}

fn (mut viewer StivViewer) run() ! {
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
	if code !in [.comma, .escape, .space, .t, .v, ._0, ._1, ._2, ._3, ._4, ._5, ._6, ._7, ._8,
		._9]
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
	} else if code == .v {
		viewer.stereo = !viewer.stereo
		viewer.layout_dirty = true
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
	has_scene := rows > footer_rows
	render_frame := has_scene && viewer.dirty
	mut patch := ''
	if render_frame {
		width, height := viewer.render(columns, rows - footer_rows)!
		if viewer.fps_since == 0 {
			viewer.fps_since = now
		} else {
			viewer.rendered_frames++
		}
		patch = viewer.screen.update(viewer.frame.rgb(), viewer.frame.width, viewer.frame.height,
			width, height, viewer.settings.mode(),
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

fn (mut viewer StivViewer) render(columns int, rows int) !(int, int) {
	// Fit and scale one view at a time so both eyes get whole cells and equal rasters.
	views := if viewer.stereo && columns >= 3 { 2 } else { 1 }
	width, height := stiv_view_size((columns - 1) / views, rows, viewer.settings.mode())
	scale := viewer.settings.scale()
	w := math.max(1, width * scale / 100)
	h := math.max(1, height * scale / 100)
	viewer.frame.resize(views * w, h)!
	options := viewer.settings.options
	if views == 1 {
		viewer.frame.render(&viewer.scene, viewer.camera, options)!
	} else {
		viewer.frame.begin(viewer.camera, viewer.scene.background)!
		for i, offset in [-stiv_eye_offset, stiv_eye_offset] {
			mut eye := viewer.camera
			eye.move_local(v3d.vec3(offset, 0, 0))
			viewer.frame.draw_view(&viewer.scene, eye, options, v3d.PixelRect{i * w, 0, w, h}, none)!
		}
		viewer.frame.finish(options.post_process)
	}
	return views * width, height
}

fn stiv_view_size(columns int, rows int, mode vit.Mode) (int, int) {
	cell_width := mode.cell_width()
	cell_height := cell_width * 2
	width_limit := math.min(demo_width, math.max(1, columns)) * cell_width
	height_limit := math.min(demo_height, math.max(1, rows)) * cell_height
	width := math.min(demo_width, math.min(width_limit, height_limit * demo_width / demo_height))
	return width, math.max(1, width * demo_height / demo_width)
}
