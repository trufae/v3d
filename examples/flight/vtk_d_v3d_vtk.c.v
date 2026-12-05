module main

import app.vtkcolor
import math
import os
import term.ui as tui
import time
import v.vmod
import v3d.stiv

#include "vtk.h"

@[typedef]
struct C.vtk_app {}

@[typedef]
struct C.vtk_control {}

@[typedef]
struct C.vtk_screen {}

@[typedef]
struct C.vtk_app_info {
	name        &char
	version     &char
	icon        &char
	description &char
	category    &char
	author      &char
	copyright   &char
	licenses    &char
}

@[typedef]
struct C.vtk_rect {
	x      i32
	y      i32
	width  i32
	height i32
}

@[typedef]
struct C.vtk_event {
	kind   i32
	key    i32
	ctrl   bool
	alt    bool
	shift  bool
	button i32
}

@[typedef]
struct C.vtk_keyboard_event {
	event  C.vtk_event
	action i32
	key_id i32
}

fn C.vtk_app_new() &C.vtk_app
fn C.vtk_app_free(&C.vtk_app) bool
fn C.vtk_app_set_desktop(&C.vtk_app, bool)
fn C.vtk_app_init(&C.vtk_app, bool) bool
fn C.vtk_app_run(&C.vtk_app) bool
fn C.vtk_app_notify(&C.vtk_app, &char, i32)
fn C.vtk_app_info_query(&C.vtk_app_info, i32, &&char) bool
fn C.vtk_app_window(&C.vtk_app, &char, i32, i32) &C.vtk_control
fn C.vtk_app_set_focus(&C.vtk_app, &C.vtk_control)
fn C.vtk_app_key_releases_available(&C.vtk_app) bool
fn C.vtk_app_every(&C.vtk_app, i32, fn (voidptr), voidptr) i32
fn C.vtk_app_cancel_timer(&C.vtk_app, i32)
fn C.vtk_window_close(&C.vtk_app, &C.vtk_control) bool
fn C.vtk_window_set_fullscreen(&C.vtk_app, &C.vtk_control, bool) bool
fn C.vtk_window_on_destroy(&C.vtk_control, fn (voidptr), voidptr)
fn C.vtk_add_menu(&C.vtk_control, &char) &C.vtk_control
fn C.vtk_menu_item(&C.vtk_control, &char, &char, fn (&C.vtk_control, voidptr), voidptr) &C.vtk_control
fn C.vtk_dialog_about(&C.vtk_app, &C.vtk_control, &C.vtk_app_info)
fn C.vtk_canvas(&C.vtk_control, i32, i32, fn (&C.vtk_control, &C.vtk_screen, voidptr), voidptr) &C.vtk_control
fn C.vtk_control_content_rect(&C.vtk_control) C.vtk_rect
fn C.vtk_control_invalidate_paint(&C.vtk_control)
fn C.vtk_control_set_expand(&C.vtk_control, bool)
fn C.vtk_control_set_focusable(&C.vtk_control, bool)
fn C.vtk_control_on_keyboard(&C.vtk_control, fn (&C.vtk_control, &C.vtk_keyboard_event, voidptr) bool, voidptr)
fn C.vtk_control_on_mouse(&C.vtk_control, fn (&C.vtk_control, &C.vtk_event, voidptr) bool, voidptr)
fn C.vtk_screen_ascii(&C.vtk_screen) bool
fn C.vtk_screen_put(&C.vtk_screen, i32, i32, u32, i32, i32, i32)
fn C.vtk_screen_text(&C.vtk_screen, i32, i32, &char, i32, i32, i32)

const vtk_flight_title = 'V3D Flight'
const vtk_flight_usage = 'Usage: vtk-flight [--fullscreen]'

@[heap]
struct VtkFlight {
	app    &C.vtk_app
	window &C.vtk_control
mut:
	game      &Flight
	canvas    &C.vtk_control = unsafe { nil }
	timer     i32
	selection int
	columns   int
	rows      int
	mode      stiv.Mode
	cells     []stiv.RasterCell
	dirty     bool = true
	failure   string
}

// The toolkit borrows callback userdata. Keep the game alive until its window is destroyed.
__global vtk_flights = map[uint]&VtkFlight{}

fn vtk_flight_info() C.vtk_app_info {
	manifest := vmod.decode(@VMOD_FILE) or { vmod.Manifest{ version: 'unknown' } }
	return C.vtk_app_info{
		name:        vtk_flight_title.str
		version:     manifest.version.str
		icon:        c'✈'
		description: c'Fly a plane in a VTK window'
		category:    c'games'
		author:      manifest.author.str
		licenses:    manifest.license.str
	}
}

fn run_vtk_flight() ! {
	args := os.args[1..]
	info := vtk_flight_info()
	argv := args.map(&char(it.str))
	if C.vtk_app_info_query(&info, i32(argv.len), &&char(argv.data)) { return }
	if args == ['--help'] {
		println(vtk_flight_usage)
		return
	}
	fullscreen := args == ['--fullscreen']
	if args.len > 0 && !fullscreen { return error(vtk_flight_usage) }
	app := C.vtk_app_new()
	defer { C.vtk_app_free(app) }
	C.vtk_app_set_desktop(app, false)
	if !C.vtk_app_init(app, false) { return error('Could not initialize VTK') }
	open_vtk_flight(app, fullscreen)!
	if !C.vtk_app_run(app) { return error('Could not run VTK') }
}

fn open_vtk_flight(app &C.vtk_app, fullscreen bool) ! {
	mut game := new_flight(fresh_seed()!)!
	window := C.vtk_app_window(app, vtk_flight_title.str, 100, 34)
	mut flight := &VtkFlight{ app: app, window: window, game: game }
	vtk_flights[uint(flight)] = flight
	graphics := C.vtk_add_menu(window, c'Graphics')
	C.vtk_menu_item(graphics, c'Settings', c',', vtk_flight_settings, flight)
	help := C.vtk_add_menu(window, c'Help')
	C.vtk_menu_item(help, c'About', c'', vtk_flight_about, flight)
	flight.canvas = C.vtk_canvas(window, 1, 1, vtk_flight_paint, flight)
	C.vtk_control_set_expand(flight.canvas, true)
	C.vtk_control_set_focusable(flight.canvas, true)
	C.vtk_control_on_keyboard(flight.canvas, vtk_flight_keyboard, flight)
	C.vtk_control_on_mouse(flight.canvas, vtk_flight_mouse, flight)
	C.vtk_window_on_destroy(window, vtk_flight_destroy, flight)
	flight.timer = C.vtk_app_every(app, 8, vtk_flight_tick, flight)
	C.vtk_app_set_focus(app, flight.canvas)
	if fullscreen { C.vtk_window_set_fullscreen(app, window, true) }
}

fn vtk_flight_settings(_ &C.vtk_control, data voidptr) {
	mut flight := unsafe { &VtkFlight(data) }
	if !flight.game.menu_open {
		flight.game.toggle_settings(time.sys_mono_now())
		flight.dirty = true
		C.vtk_control_invalidate_paint(flight.canvas)
	}
	C.vtk_app_set_focus(flight.app, flight.canvas)
}

fn vtk_flight_about(_ &C.vtk_control, data voidptr) {
	flight := unsafe { &VtkFlight(data) }
	info := vtk_flight_info()
	C.vtk_dialog_about(flight.app, flight.window, &info)
}

fn vtk_flight_destroy(data voidptr) {
	flight := unsafe { &VtkFlight(data) }
	C.vtk_app_cancel_timer(flight.app, flight.timer)
	vtk_flights.delete(uint(data))
}

fn vtk_flight_tick(data voidptr) {
	flight := unsafe { &VtkFlight(data) }
	if flight.failure == '' && !flight.game.menu_open
		&& flight.game.settings.frame_wait(time.sys_mono_now()) == 0 {
		C.vtk_control_invalidate_paint(flight.canvas)
	}
}

fn vtk_flight_paint(canvas &C.vtk_control, screen &C.vtk_screen, data voidptr) {
	mut flight := unsafe { &VtkFlight(data) }
	area := C.vtk_control_content_rect(canvas)
	columns := math.min(int(area.width), 240)
	if columns < 1 || area.height < 1 { return }
	rows := flight.game.terminal_scene_rows(int(area.height))
	mode := flight.game.settings.mode()
	glyphs := if C.vtk_screen_ascii(screen) { mode.ascii_fallback() } else { mode }
	now := time.sys_mono_now()
	due := !flight.game.menu_open && flight.game.settings.begin_frame(now)
	if flight.failure == '' && (due || flight.dirty || flight.columns != columns
		|| flight.rows != rows || flight.mode != glyphs) {
		flight.refresh(columns, rows, glyphs, now) or { flight.failure = err.msg() }
	}
	if flight.failure != '' {
		C.vtk_screen_text(screen, area.x, area.y, flight.failure.str, 15, 0, 0)
		return
	}
	depth := flight.game.settings.color_depth()
	for i, cell in flight.cells {
		vtk_flight_put(screen, area.x + i32(i % columns), area.y + 1 + i32(i / columns), cell, depth)
	}
	hud := flight.game.terminal_hud(columns)
	C.vtk_screen_text(screen, area.x, area.y, hud.str, 15, 0, 0)
	if rows >= minimap_height && columns >= minimap_width + 18 {
		for i, cell in flight.game.minimap_cells(glyphs) {
			vtk_flight_put(screen, area.x + i32(columns - minimap_width + i % minimap_width),
				area.y + 1 + i32(i / minimap_width), cell, depth)
		}
	}
	for i, line in flight.game.terminal_footer(flight.selection) {
		y := area.y + i32(rows + 1 + i)
		if y >= area.y + area.height { break }
		C.vtk_screen_text(screen, area.x, y, line.str, 15, 0, 0)
	}
}

fn (mut flight VtkFlight) refresh(columns int, rows int, mode stiv.Mode, now u64) ! {
	if !flight.game.menu_open { flight.game.advance(now) }
	if rows > 0 {
		width, height := flight.game.render_terminal_scene(columns, rows, mode, now)!
		flight.cells = stiv.raster_cells_scaled(flight.game.pixels, flight.game.frame.width,
			flight.game.frame.height, width, height, mode)!
	} else {
		flight.cells = []
	}
	flight.columns, flight.rows, flight.mode = columns, rows, mode
	flight.dirty = false
}

fn vtk_flight_put(screen &C.vtk_screen, x i32, y i32, cell stiv.RasterCell, depth stiv.ColorDepth) {
	fg := if color := cell.fg { vtkcolor.encode(color, depth) } else { 15 }
	bg := if color := cell.bg { vtkcolor.encode(color, depth) } else { 0 }
	C.vtk_screen_put(screen, x, y, u32(cell.glyph), i32(fg), i32(bg), 0)
}

fn vtk_flight_keyboard(canvas &C.vtk_control, input &C.vtk_keyboard_event, data voidptr) bool {
	mut flight := unsafe { &VtkFlight(data) }
	event := input.event
	if event.kind == C.VTK_EVENT_FOCUS_OUT {
		flight.game.keys.clear()
		return false
	}
	if event.kind == C.VTK_EVENT_FOCUS_IN {
		if C.vtk_app_key_releases_available(flight.app) { flight.game.keys.enable_releases() }
		return false
	}
	if event.kind != C.VTK_EVENT_KEY { return false }
	if input.action == C.VTK_KEY_RELEASE {
		flight.game.keys.up(vtk_flight_key(input.key_id))
		return false
	}
	if event.ctrl || event.alt { return false }
	code := vtk_flight_key(event.key)
	if code == .null { return false }
	if flight.game.menu_open {
		if selection := flight.game.settings_key(settings_direction(code), flight.selection,
			terminal_settings_keys) {
			flight.selection = selection
			flight.dirty = true
			C.vtk_control_invalidate_paint(canvas)
			return true
		}
	}
	was_menu := flight.game.menu_open
	quit := flight.game.key_down(code, time.sys_mono_now()) or {
		C.vtk_app_notify(flight.app, err.msg().str, 4000)
		return true
	}
	if quit {
		C.vtk_window_close(flight.app, flight.window)
	} else if was_menu || flight.game.menu_open {
		flight.dirty = true
		C.vtk_control_invalidate_paint(canvas)
	}
	return true
}

fn vtk_flight_key(key i32) tui.KeyCode {
	return match key {
		C.VTK_KEY_UP { .up }
		C.VTK_KEY_DOWN { .down }
		C.VTK_KEY_LEFT { .left }
		C.VTK_KEY_RIGHT { .right }
		C.VTK_KEY_ESCAPE { .escape }
		else {
			code := if key >= `A` && key <= `Z` { key + 32 } else { key }
			if code >= 32 && code < 127 {
				tui.KeyCode.from(int(code)) or { tui.KeyCode.null }
			} else {
				.null
			}
		}
	}
}

fn vtk_flight_mouse(_ &C.vtk_control, event &C.vtk_event, data voidptr) bool {
	mut flight := unsafe { &VtkFlight(data) }
	direction := match event.button {
		C.VTK_MOUSE_WHEEL_UP {
			if event.shift { tui.Direction.left } else { .up }
		}
		C.VTK_MOUSE_WHEEL_DOWN {
			if event.shift { tui.Direction.right } else { .down }
		}
		C.VTK_MOUSE_WHEEL_LEFT { tui.Direction.right }
		C.VTK_MOUSE_WHEEL_RIGHT { tui.Direction.left }
		else { return false }
	}
	flight.game.turn_with_wheel(direction)
	return true
}
