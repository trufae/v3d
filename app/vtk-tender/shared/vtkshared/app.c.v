// This adapter uses the C API from VTK's shared build.
@[has_globals]
module vtkshared

#include "vtk.h"

fn C.vtk_app_new() &C.vtk_app
fn C.vtk_app_free(&C.vtk_app) bool
fn C.vtk_app_init(&C.vtk_app, bool) bool
fn C.vtk_app_run(&C.vtk_app) bool
fn C.vtk_app_notify(&C.vtk_app, &char, i32)
fn C.vtk_app_set_theme(&C.vtk_app, i32) bool
fn C.vtk_app_set_mouse_motion(&C.vtk_app, bool)
fn C.vtk_app_set_copy_shortcut(&C.vtk_app, bool)
fn C.vtk_app_window(&C.vtk_app, &char, i32, i32) &C.vtk_control
fn C.vtk_window_close(&C.vtk_app, &C.vtk_control) bool
fn C.vtk_window_on_destroy(&C.vtk_control, fn (voidptr), voidptr)
fn C.vtk_window_maximize(&C.vtk_app, &C.vtk_control)
fn C.vtk_app_set_focus(&C.vtk_app, &C.vtk_control)
fn C.vtk_app_set_clipboard_text(&C.vtk_app, &char)
fn C.vtk_app_copy_clipboard_text(&C.vtk_app, &char, uint) uint

@[heap]
pub struct App {
mut:
	handle &C.vtk_app
	controls []&Ctl
}

// libvtk retains userdata as raw pointers. Keep the V closures and controls
// rooted in the executable until the C app has released them.
__global (
	live_apps = map[uint]&App{}
)

pub fn new_app() &App {
	app := &App{ handle: C.vtk_app_new() }
	live_apps[uint(app)] = app
	return app
}

pub fn borrow_app(handle &C.vtk_app) &App {
	return &App{ handle: handle }
}

pub fn (mut app App) release_on_destroy(window &Ctl) {
	live_apps[uint(&app)] = &app
	C.vtk_window_on_destroy(window.handle, on_app_window_destroy, &app)
}

fn on_app_window_destroy(userdata voidptr) {
	live_apps.delete(uint(userdata))
}

pub fn (mut app App) init() ! {
	if !C.vtk_app_init(app.handle, false) {
		return error('could not initialize the VTK terminal')
	}
}

pub fn (mut app App) fini() {
	if C.vtk_app_free(app.handle) {
		live_apps.delete(uint(&app))
		app.handle = unsafe { nil }
		app.controls = []
	}
}

pub fn (mut app App) run() ! {
	if !C.vtk_app_run(app.handle) {
		return error('could not run the VTK terminal')
	}
}

pub fn (mut app App) notify(text string, timeout_ms int) {
	C.vtk_app_notify(app.handle, &char(text.str), i32(timeout_ms))
}

pub fn (mut app App) set_dark_theme() {
	C.vtk_app_set_theme(app.handle, C.VTK_THEME_DARK)
}

pub fn (mut app App) set_mouse_motion(enabled bool) {
	C.vtk_app_set_mouse_motion(app.handle, enabled)
}

pub fn (mut app App) set_copy_shortcut() {
	C.vtk_app_set_copy_shortcut(app.handle, true)
}

pub fn (mut app App) window(title string, width int, height int) &Ctl {
	window := &Ctl{
		app:     &app
		handle:  C.vtk_app_window(app.handle, &char(title.str), i32(width), i32(height))
		caption: title
	}
	app.controls << window
	return window
}

pub fn (mut app App) maximize(mut window Ctl) {
	C.vtk_window_maximize(app.handle, window.handle)
}

pub fn (mut app App) close(mut window Ctl) bool {
	return C.vtk_window_close(app.handle, window.handle)
}

pub fn (mut app App) set_focus(control &Ctl) {
	C.vtk_app_set_focus(app.handle, control.handle)
}

pub fn (mut app App) clipboard_set(text string) {
	C.vtk_app_set_clipboard_text(app.handle, &char(text.str))
}

pub fn (app &App) clipboard_text() string {
	length := int(C.vtk_app_copy_clipboard_text(app.handle, unsafe { nil }, 0))
	mut buffer := []u8{len: length + 1}
	C.vtk_app_copy_clipboard_text(app.handle, &char(buffer.data), uint(buffer.len))
	return buffer[..length].bytestr()
}
