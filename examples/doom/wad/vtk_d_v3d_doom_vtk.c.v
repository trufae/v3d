module main

import app.vtkcolor
import math
import os
import term.ui as tui
import time
import v.vmod
import vit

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
	kind    i32
	key     i32
	ctrl    bool
	alt     bool
	x       i32
	y       i32
	button  i32
	pressed bool
	motion  bool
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
fn C.vtk_app_quit(&C.vtk_app)
fn C.vtk_app_info_query(&C.vtk_app_info, i32, &&char) bool
fn C.vtk_app_window(&C.vtk_app, &char, i32, i32) &C.vtk_control
fn C.vtk_app_set_focus(&C.vtk_app, &C.vtk_control)
fn C.vtk_app_key_releases_available(&C.vtk_app) bool
fn C.vtk_app_every(&C.vtk_app, i32, fn (voidptr), voidptr) i32
fn C.vtk_app_cancel_timer(&C.vtk_app, i32)
fn C.vtk_window_set_fullscreen(&C.vtk_app, &C.vtk_control, bool) bool
fn C.vtk_window_on_destroy(&C.vtk_control, fn (voidptr), voidptr)
fn C.vtk_add_menu(&C.vtk_control, &char) &C.vtk_control
fn C.vtk_menu_item(&C.vtk_control, &char, &char, fn (&C.vtk_control, voidptr), voidptr) &C.vtk_control
fn C.vtk_dialog_about(&C.vtk_app, &C.vtk_control, &C.vtk_app_info)
fn C.vtk_canvas(&C.vtk_control, i32, i32, fn (&C.vtk_control, &C.vtk_screen, voidptr), voidptr) &C.vtk_control
fn C.vtk_control_content_rect(&C.vtk_control) C.vtk_rect
fn C.vtk_control_set_expand(&C.vtk_control, bool)
fn C.vtk_control_set_focusable(&C.vtk_control, bool)
fn C.vtk_control_on_keyboard(&C.vtk_control, fn (&C.vtk_control, &C.vtk_keyboard_event, voidptr) bool, voidptr)
fn C.vtk_control_on_mouse(&C.vtk_control, fn (&C.vtk_control, &C.vtk_event, voidptr) bool, voidptr)
fn C.vtk_control_set_mouse_capture(&C.vtk_control, bool)
fn C.vtk_control_invalidate_paint(&C.vtk_control)
fn C.vtk_screen_ascii(&C.vtk_screen) bool
fn C.vtk_screen_put(&C.vtk_screen, i32, i32, u32, i32, i32, i32)
fn C.vtk_screen_text(&C.vtk_screen, i32, i32, &char, i32, i32, i32)

fn C.v3d_doom_on_quit(fn ())
fn C.I_Quit()

const vtk_doom_title = 'V3D Doom'
const vtk_doom_usage = 'Usage: vtk-doom [--fullscreen] [-iwad PATH] [Doom options]
Loads doom1.wad beside the executable or in the current directory by default.'

__global vtk_doom_quit_requested bool

@[heap]
struct VtkDoom {
	app    &C.vtk_app
	window &C.vtk_control
mut:
	canvas   &C.vtk_control = unsafe { nil }
	timer    i32
	renderer DoomRenderer
	input    DoomInput
	menu     DoomMenu
	mode     vit.Mode = .blocks
	failure  string
}

fn vtk_doom_info() C.vtk_app_info {
	manifest := vmod.decode(@VMOD_FILE) or { vmod.Manifest{ version: 'unknown' } }
	return C.vtk_app_info{
		name:        vtk_doom_title.str
		version:     manifest.version.str
		icon:        c'▣'
		description: c'Play Doom with the v3d renderer in a VTK window'
		category:    c'games'
		author:      manifest.author.str
		licenses:    c'MIT, GPL-2.0-or-later'
	}
}

fn run() ! {
	args := os.args[1..]
	info := vtk_doom_info()
	argv := args.map(&char(it.str))
	if C.vtk_app_info_query(&info, i32(argv.len), &&char(argv.data)) {
		return
	}
	if args.len > 0 && args[0] in ['-h', '--help'] {
		println(vtk_doom_usage)
		return
	}

	bundled_wad := os.join_path(os.dir(os.executable()), 'doom1.wad')
	default_iwad := if os.is_file(bundled_wad) { bundled_wad } else { 'doom1.wad' }
	options := parse_options(args.filter(it != '--fullscreen'), default_iwad)!
	if options.frontend != .automatic {
		return error(vtk_doom_usage)
	}
	renderer := prepare_doom(options, 160, 120)!
	C.v3d_doom_on_quit(vtk_doom_request_quit)
	C.fflush(unsafe { nil })

	app := C.vtk_app_new()
	defer {
		C.vtk_app_free(app)
		if !vtk_doom_quit_requested {
			C.I_Quit()
		}
	}
	C.vtk_app_set_desktop(app, false)
	if !C.vtk_app_init(app, false) {
		return error('Could not initialize VTK')
	}
	window := C.vtk_app_window(app, vtk_doom_title.str, 100, 34)
	mut viewer := &VtkDoom{ app: app, window: window, renderer: renderer }
	graphics := C.vtk_add_menu(window, c'Graphics')
	C.vtk_menu_item(graphics, c'Settings', c',', vtk_doom_settings, viewer)
	help := C.vtk_add_menu(window, c'Help')
	C.vtk_menu_item(help, c'About', c'', vtk_doom_about, viewer)
	viewer.canvas = C.vtk_canvas(window, 1, 1, vtk_doom_paint, viewer)
	C.vtk_control_set_expand(viewer.canvas, true)
	C.vtk_control_set_focusable(viewer.canvas, true)
	C.vtk_control_on_keyboard(viewer.canvas, vtk_doom_keyboard, viewer)
	C.vtk_control_on_mouse(viewer.canvas, vtk_doom_mouse, viewer)
	C.vtk_control_set_mouse_capture(viewer.canvas, true)
	C.vtk_window_on_destroy(window, vtk_doom_destroy, viewer)
	viewer.timer = C.vtk_app_every(app, 16, vtk_doom_tick, viewer)
	C.vtk_app_set_focus(app, viewer.canvas)
	if '--fullscreen' in args {
		C.vtk_window_set_fullscreen(app, window, true)
	}
	if !C.vtk_app_run(app) {
		return error('Could not run VTK')
	}
	if viewer.failure != '' {
		return error(viewer.failure)
	}
}

fn vtk_doom_request_quit() {
	vtk_doom_quit_requested = true
}

fn vtk_doom_destroy(data voidptr) {
	viewer := unsafe { &VtkDoom(data) }
	C.vtk_app_cancel_timer(viewer.app, viewer.timer)
}

fn vtk_doom_settings(_ &C.vtk_control, data voidptr) {
	mut viewer := unsafe { &VtkDoom(data) }
	viewer.toggle_settings()
	C.vtk_app_set_focus(viewer.app, viewer.canvas)
}

fn (mut viewer VtkDoom) toggle_settings() {
	viewer.input.suppress(mut viewer.renderer)
	viewer.menu.toggle()
	C.vtk_control_invalidate_paint(viewer.canvas)
}

fn vtk_doom_about(_ &C.vtk_control, data voidptr) {
	viewer := unsafe { &VtkDoom(data) }
	info := vtk_doom_info()
	C.vtk_dialog_about(viewer.app, viewer.window, &info)
}

fn vtk_doom_tick(data voidptr) {
	mut viewer := unsafe { &VtkDoom(data) }
	releases := C.vtk_app_key_releases_available(viewer.app)
	viewer.input.release_stale_keys(time.sys_mono_now(), releases)
	if !viewer.menu.paused {
		viewer.input.look(mut viewer.renderer, releases)
		viewer.renderer.tick()
	}
	if vtk_doom_quit_requested {
		C.vtk_app_quit(viewer.app)
		return
	}
	changed := viewer.renderer.render() or {
		viewer.failure = err.msg()
		C.vtk_app_quit(viewer.app)
		return
	}
	if changed {
		C.vtk_control_invalidate_paint(viewer.canvas)
	}
}

fn vtk_doom_paint(canvas &C.vtk_control, screen &C.vtk_screen, data voidptr) {
	viewer := unsafe { &VtkDoom(data) }
	area := C.vtk_control_content_rect(canvas)
	if area.width <= 0 || area.height <= 0 {
		return
	}
	mut header_rows := i32(1)
	if viewer.menu.open {
		C.vtk_screen_text(screen, area.x, area.y, c'Settings   J/K Select   Enter Change   ,/Esc Close',
			15, 0, 0)
		visible := math.min(settings_rows, int(area.height) - 1)
		first := math.max(0, viewer.menu.selection - visible + 1)
		for slot in 0 .. visible {
			row := first + slot
			marker := if row == viewer.menu.selection { '> ' } else { '  ' }
			line := marker + viewer.renderer.settings.line(row)
			C.vtk_screen_text(screen, area.x, area.y + i32(slot + 1), line.str, 15, 0, 0)
		}
		header_rows += i32(visible)
	} else {
		C.vtk_screen_text(screen, area.x, area.y, c'P/click fire  WASD move  Q/E strafe  J/K look  . center  R run  M cells  , settings',
			15, 0, 0)
	}
	if area.height <= header_rows {
		return
	}
	// Use the same Vit rasterizers even when the VTK C API predates mosaic.
	frame := &viewer.renderer.frame
	mode := if C.vtk_screen_ascii(screen) { viewer.mode.ascii_fallback() } else { viewer.mode }
	target := vit.fit(frame.width, frame.height, int(area.width), int(area.height - header_rows)) or { return }
	image := vit.raster(frame.rgb(), frame.width, frame.height, .rgb8) or { return }
	grid := image.grid(target.columns, target.rows, mode, sampling: .edge) or { return }
	for y in 0 .. target.rows {
		row := grid.row(y) or { continue }
		for x in 0 .. target.columns {
			cell := row.cell(x) or { continue }
			fg := if color := cell.fg { vtkcolor.encode(color, .truecolor) } else { 15 }
			bg := if color := cell.bg { vtkcolor.encode(color, .truecolor) } else { 0 }
			C.vtk_screen_put(screen, area.x + i32(target.left + x), area.y + header_rows +
				i32(target.top + y), u32(cell.glyph), i32(fg), i32(bg), 0)
		}
	}
}

fn vtk_doom_mouse(canvas &C.vtk_control, event &C.vtk_event, data voidptr) bool {
	mut viewer := unsafe { &VtkDoom(data) }
	if viewer.menu.open || (event.button != C.VTK_MOUSE_LEFT && !viewer.input.buttons.mouse_down) {
		return false
	}
	if event.pressed && !event.motion {
		C.vtk_app_set_focus(viewer.app, canvas)
	}
	viewer.input.mouse(mut viewer.renderer, event.x, event.y, event.pressed, event.motion)
	return true
}

fn vtk_doom_keyboard(canvas &C.vtk_control, input &C.vtk_keyboard_event, data voidptr) bool {
	mut viewer := unsafe { &VtkDoom(data) }
	event := input.event
	if event.kind == C.VTK_EVENT_FOCUS_OUT {
		viewer.input.clear(mut viewer.renderer)
	}
	if event.kind != C.VTK_EVENT_KEY {
		return false
	}
	if input.action == C.VTK_KEY_RELEASE {
		viewer.input.release_key(vtk_doom_key(input.key_id))
		return false
	}
	key := vtk_doom_key(event.key)
	if event.ctrl && key in [.c, .q, .x] {
		C.vtk_app_quit(viewer.app)
		return true
	}
	if event.ctrl || event.alt || key in [.null, .f11, .f12] {
		return false
	}
	now := time.sys_mono_now()
	viewer.input.release_stale_keys(now, C.vtk_app_key_releases_available(viewer.app))
	if key == .comma || (key == .escape && viewer.menu.open) {
		if !viewer.input.remember_repeat(key, now) {
			viewer.toggle_settings()
			viewer.input.held[key] = HeldKey{ last: now }
		}
	} else if viewer.menu.open {
		if !viewer.input.remember_repeat(key, now) {
			if viewer.menu.key(key) {
				viewer.renderer.settings.toggle(viewer.menu.selection)
				viewer.renderer.refresh()
			}
			viewer.input.held[key] = HeldKey{ last: now }
			C.vtk_control_invalidate_paint(canvas)
		}
	} else {
		if key == .m && key !in viewer.input.held {
			viewer.mode = next_cell_mode(viewer.mode)
			C.vtk_control_invalidate_paint(canvas)
		}
		viewer.input.hold_key(mut viewer.renderer, key, now)
	}
	return true
}

fn vtk_doom_key(key i32) tui.KeyCode {
	if key >= C.VTK_KEY_F1 && key <= C.VTK_KEY_F12 {
		return tui.KeyCode.from(int(tui.KeyCode.f1) + int(key - C.VTK_KEY_F1)) or {
			tui.KeyCode.null
		}
	}
	return match key {
		C.VTK_KEY_UP { .up }
		C.VTK_KEY_DOWN { .down }
		C.VTK_KEY_LEFT { .left }
		C.VTK_KEY_RIGHT { .right }
		else {
			code := if key >= `A` && key <= `Z` { key + 32 } else { key }
			tui.KeyCode.from(int(code)) or { tui.KeyCode.null }
		}
	}
}
