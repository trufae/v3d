module main

import examples.demo
import math
import os
import term
import term.ui as tui
import time
import v3d
import v3d.stiv

const stiv_controls = 'Space jump  T animate  , options  Esc quit  W/S move  Arrows look'
const stiv_menu_rows = 10
const stiv_raster_scales = [100, 90, 80, 75, 67, 60, 50, 40, 33, 25]!
const stiv_fps_caps = [0, 10, 20, 30, 60]!
const stiv_input_wait = 10 * time.millisecond

struct StivViewer {
mut:
	terminal           &tui.Context = unsafe { nil }
	ascii              bool
	color              bool
	background_color   bool = true
	frame              v3d.Frame
	screen             stiv.Screen
	input              StivInput
	scene              v3d.Scene
	camera             v3d.Camera
	jump               demo.CameraJump
	options            v3d.RenderOptions
	raster_scale_index int
	fps_cap_index      int = 3
	next_frame         u64
	clip_time          f64
	playing            bool = true
	dirty              bool = true
	menu_open          bool
	layout_dirty       bool
	footer_dirty       bool
	clock              time.StopWatch
	fps_since          u64
	rendered_frames    int
	fps                int
	columns            int
	rows               int
}

fn run_stiv_viewer(mode stiv.Mode, seconds f64) ! {
	if os.is_atty(0) <= 0 || os.is_atty(1) <= 0 || os.getenv('TERM') == 'dumb' {
		return error('interactive STIV requires a terminal on stdin and stdout')
	}
	mut viewer := &StivViewer{
		ascii:            mode.is_ascii()
		color:            mode !in [.braille_mono, .ascii]
		background_color: mode !in [.braille_foreground, .ascii_color]
		scene:            demo.scene()!
		camera:           demo.camera()
		clip_time:        seconds
		clock:            time.new_stopwatch()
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
		if !viewer.menu_open && viewer.input.press(code, now) {
			viewer.input.taps[int(code)] = true
		}
		return
	}
	if code !in [.comma, .escape, .space, .t, ._0, ._1, ._2, ._3, ._4, ._5, ._6, ._7, ._8, ._9]
		|| !viewer.input.press(code, now) {
		return
	}
	if code == .comma || (code == .escape && viewer.menu_open) {
		viewer.menu_open = !viewer.menu_open
		viewer.layout_dirty = true
		viewer.input.stop_movement()
		return
	}
	if code == .escape {
		stiv_cleanup(viewer)
		exit(0)
	}
	if viewer.menu_open {
		match code {
			._0 {
				viewer.fps_cap_index = (viewer.fps_cap_index + 1) % stiv_fps_caps.len
				viewer.next_frame = 0
				viewer.fps = 0
				viewer.rendered_frames = 0
				viewer.fps_since = 0
				viewer.footer_dirty = true
				return
			}
			._1 { viewer.options.reflections = !viewer.options.reflections }
			._2 { viewer.options.bump_mapping = !viewer.options.bump_mapping }
			._3 { viewer.options.bilinear_textures = !viewer.options.bilinear_textures }
			._4 { viewer.options.fog = !viewer.options.fog }
			._5 {
				viewer.raster_scale_index = (viewer.raster_scale_index + 1) % stiv_raster_scales.len
			}
			._6 {
				viewer.raster_scale_index = (viewer.raster_scale_index + stiv_raster_scales.len - 1) %
					stiv_raster_scales.len
			}
			._7 { viewer.background_color = !viewer.background_color }
			._8 {
				viewer.ascii = !viewer.ascii
				viewer.layout_dirty = true
			}
			._9 { viewer.color = !viewer.color }
			else { return }
		}
		viewer.dirty = true
		viewer.footer_dirty = true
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
	viewer.input.taps.clear()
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
	cap := stiv_fps_caps[viewer.fps_cap_index]
	if !viewer.frame_due(now, cap) {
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
	footer_rows := if viewer.menu_open { stiv_menu_rows } else { 1 }
	raster_scale := stiv_raster_scales[viewer.raster_scale_index]
	has_scene := rows > footer_rows
	render_frame := has_scene && viewer.dirty
	mut patch := ''
	if render_frame {
		mode := viewer.display_mode()
		width, height := stiv_frame_size(columns, rows - footer_rows, mode)
		raster_width := math.max(1, width * raster_scale / 100)
		raster_height := math.max(1, height * raster_scale / 100)
		viewer.frame.resize(raster_width, raster_height)!
		viewer.frame.render_with_options(&viewer.scene, viewer.camera, viewer.options)!
		if viewer.fps_since == 0 {
			viewer.fps_since = now
		} else {
			viewer.rendered_frames++
		}
		patch = viewer.screen.update(viewer.frame.rgb(), raster_width, raster_height, width,
			height, mode)!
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
		viewer.write_footer(first_line, raster_scale, viewer.footer_dirty)
		viewer.footer_dirty = false
	}
	// Park the cursor in the unused rightmost column before presenting the patch.
	viewer.terminal.set_cursor_position(columns, rows)
	viewer.terminal.write('\x1b[?2026l')
	viewer.terminal.flush()
}

fn (mut viewer StivViewer) frame_due(now u64, cap int) bool {
	if cap == 0 {
		return true
	}
	if now < viewer.next_frame {
		// Wake periodically to service input even at low frame rates.
		wait := time.Duration(i64(viewer.next_frame - now))
		time.sleep(math.max(time.millisecond, math.min(wait, stiv_input_wait)))
		return false
	}
	interval := u64(time.second) / u64(cap)
	// Keep the cadence after small sleep overshoots and skip missed frames.
	if viewer.next_frame == 0 || now - viewer.next_frame >= interval / 2 {
		viewer.next_frame = now + interval
	} else {
		viewer.next_frame += interval
	}
	return true
}

fn (viewer &StivViewer) display_mode() stiv.Mode {
	if !viewer.color {
		return if viewer.ascii { .ascii } else { .braille_mono }
	}
	if viewer.ascii {
		return if viewer.background_color { .ascii_background } else { .ascii_color }
	}
	return if viewer.background_color { .braille } else { .braille_foreground }
}

fn (mut viewer StivViewer) write_footer(first_line int, raster_scale int, full bool) {
	if viewer.menu_open {
		viewer.write_line(first_line, '${viewer.fps} FPS  Render options  (, or Esc to close)')
		if !full {
			return
		}
		glyphs := if viewer.ascii { 'ASCII' } else { 'Braille' }
		color := if viewer.color { 'truecolor' } else { 'monochrome' }
		cap := stiv_fps_caps[viewer.fps_cap_index]
		cap_label := if cap == 0 { 'Max' } else { cap.str() }
		lines := [
			'1  Reflections: ${on_off(viewer.options.reflections)}',
			'2  Bump mapping: ${on_off(viewer.options.bump_mapping)}',
			'3  Bilinear textures: ${on_off(viewer.options.bilinear_textures)}',
			'4  Fog: ${on_off(viewer.options.fog)}',
			'5/6  Raster scale: ${raster_scale}%  (smaller/larger)',
			'7  Background color: ${on_off(viewer.background_color)}',
			'8  Glyphs: ${glyphs}',
			'9  Color: ${color}',
			'0  FPS cap: ${cap_label}',
		]!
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

fn on_off(enabled bool) string {
	return if enabled { 'on' } else { 'off' }
}

fn stiv_frame_size(columns int, rows int, mode stiv.Mode) (int, int) {
	cell_width := if mode.is_ascii() { 1 } else { 2 }
	cell_height := cell_width * 2
	width_limit := math.min(demo_width, math.max(1, columns - 1)) * cell_width
	height_limit := math.min(demo_height, math.max(1, rows)) * cell_height
	width := math.min(demo_width, math.min(width_limit, height_limit * demo_width / demo_height))
	return width, math.max(1, width * demo_height / demo_width)
}
