module vtkshared

fn C.vtk_control_set_text(&C.vtk_control, &char)
fn C.vtk_control_content_rect(&C.vtk_control) C.vtk_rect
fn C.vtk_control_invalidate_paint(&C.vtk_control)
fn C.vtk_control_has_mouse_capture(&C.vtk_control) bool
fn C.vtk_control_set_mouse_capture(&C.vtk_control, bool)
fn C.vtk_control_set_expand(&C.vtk_control, bool)
fn C.vtk_control_set_focusable(&C.vtk_control, bool)
fn C.vtk_control_on_key(&C.vtk_control, fn (&C.vtk_control, &C.vtk_event, voidptr) bool, voidptr)
fn C.vtk_control_on_mouse(&C.vtk_control, fn (&C.vtk_control, &C.vtk_event, voidptr) bool, voidptr)
fn C.vtk_window_on_close(&C.vtk_control, fn (&C.vtk_control, voidptr) bool, voidptr)
fn C.vtk_canvas(&C.vtk_control, i32, i32, fn (&C.vtk_control, &C.vtk_screen, voidptr), voidptr) &C.vtk_control
fn C.vtk_add_menu(&C.vtk_control, &char) &C.vtk_control
fn C.vtk_menu_separator(&C.vtk_control)
fn C.vtk_menu_item(&C.vtk_control, &char, &char, fn (&C.vtk_control, voidptr), voidptr) &C.vtk_control

type ActionCallback = fn (mut Ctl, mut App)
type InputCallback = fn (mut Ctl, Event, mut App) bool
type CloseCallback = fn (mut Ctl, mut App) bool
type PaintCallback = fn (mut Ctl, mut Screen)

@[heap]
pub struct Ctl {
mut:
	app     &App @[required]
	handle  &C.vtk_control = unsafe { nil }
	caption string
	key     ?InputCallback
	mouse   ?InputCallback
	close   ?CloseCallback
	paint   ?PaintCallback
	action  ?ActionCallback
}

fn (mut parent Ctl) child() &Ctl {
	child := &Ctl{ app: parent.app }
	parent.app.controls << child
	return child
}

pub fn (c &Ctl) text() string {
	return c.caption
}

pub fn (mut c Ctl) set_text(text string) {
	c.caption = text
	C.vtk_control_set_text(c.handle, &char(text.str))
}

pub fn (c &Ctl) content_rect() Rect {
	return rect_from_c(C.vtk_control_content_rect(c.handle))
}

pub fn (c &Ctl) invalidate_paint() {
	C.vtk_control_invalidate_paint(c.handle)
}

pub fn (c &Ctl) has_mouse_capture() bool {
	return C.vtk_control_has_mouse_capture(c.handle)
}

pub fn (mut c Ctl) on_key(key InputCallback) {
	c.key = key
	C.vtk_control_on_key(c.handle, on_key, &c)
}

fn on_key(_ &C.vtk_control, event &C.vtk_event, userdata voidptr) bool {
	mut c := unsafe { &Ctl(userdata) }
	if callback := c.key {
		return callback(mut c, event_from_c(event), mut c.app)
	}
	return false
}

fn on_mouse(_ &C.vtk_control, event &C.vtk_event, userdata voidptr) bool {
	mut c := unsafe { &Ctl(userdata) }
	if callback := c.mouse {
		return callback(mut c, event_from_c(event), mut c.app)
	}
	return false
}

pub fn (mut c Ctl) on_close(close CloseCallback) {
	c.close = close
	C.vtk_window_on_close(c.handle, on_close, &c)
}

fn on_close(_ &C.vtk_control, userdata voidptr) bool {
	mut c := unsafe { &Ctl(userdata) }
	if callback := c.close {
		return callback(mut c, mut c.app)
	}
	return true
}

pub fn (mut parent Ctl) add_editor_canvas(paint PaintCallback, mouse InputCallback, key InputCallback) &Ctl {
	mut canvas := parent.child()
	canvas.paint = paint
	canvas.mouse = mouse
	canvas.handle = C.vtk_canvas(parent.handle, 1, 1, on_paint, canvas)
	C.vtk_control_set_expand(canvas.handle, true)
	C.vtk_control_set_focusable(canvas.handle, true)
	C.vtk_control_set_mouse_capture(canvas.handle, true)
	C.vtk_control_on_mouse(canvas.handle, on_mouse, canvas)
	canvas.on_key(key)
	return canvas
}

fn on_paint(_ &C.vtk_control, handle &C.vtk_screen, userdata voidptr) {
	mut c := unsafe { &Ctl(userdata) }
	if callback := c.paint {
		mut screen := Screen{ handle: unsafe { handle }, ascii: C.vtk_screen_ascii(handle) }
		callback(mut c, mut screen)
	}
}

pub fn (mut parent Ctl) add_menu(title string) &Ctl {
	mut menu := parent.child()
	menu.handle = C.vtk_add_menu(parent.handle, &char(title.str))
	return menu
}

pub fn (mut menu Ctl) menu_separator() {
	C.vtk_menu_separator(menu.handle)
}

@[params]
pub struct MenuItemOptions {
pub:
	shortcut string
}

pub fn (mut menu Ctl) menu_item(title string, action ActionCallback, options MenuItemOptions) &Ctl {
	mut item := menu.child()
	item.action = action
	item.handle = C.vtk_menu_item(menu.handle, &char(title.str), &char(options.shortcut.str),
		on_menu_item, item)
	return item
}

fn on_menu_item(_ &C.vtk_control, userdata voidptr) {
	mut c := unsafe { &Ctl(userdata) }
	if callback := c.action {
		callback(mut c, mut c.app)
	}
}
