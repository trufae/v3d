module main

import gg
import math
import sokol.sapp
import term.ui as tui
import v3d.ggframe

// The window renders the v3d scene and scales it to the window.
struct WindowViewer {
mut:
	renderer   DoomRenderer
	context    &gg.Context = unsafe { nil }
	presenter  ggframe.Presenter
	held       map[gg.KeyCode]u8
	buttons    DoomButtons
	mouse_look bool
	menu       DoomMenu
	look_up    bool
	look_down  bool
}

fn play_window(mut renderer DoomRenderer) ! {
	mut viewer := &WindowViewer{
		renderer:  renderer
		presenter: ggframe.Presenter{ pixel_aspect: f32(5) / 6 }
	}
	viewer.context = gg.new_context(
		width:         960
		height:        640
		create_window: true
		window_title:  'Doom · v3d scene'
		bg_color:      gg.rgb(6, 8, 10)
		user_data:     viewer
		cleanup_fn:    window_cleanup
		frame_fn:      window_draw
		event_fn:      window_event
	)
	viewer.context.run()
}

fn window_cleanup(data voidptr) {
	mut viewer := unsafe { &WindowViewer(data) }
	viewer.set_mouse_look(false)
	viewer.presenter.release(mut viewer.context)
}

fn window_draw(data voidptr) {
	mut viewer := unsafe { &WindowViewer(data) }
	if !viewer.menu.paused {
		viewer.renderer.look(0, look_step * f32(int(viewer.look_up) - int(viewer.look_down)))
		viewer.renderer.tick()
	}
	if viewer.mouse_look && C.v3d_doom_can_look() == 0 {
		viewer.set_mouse_look(false)
	}
	if viewer.renderer.render() or { panic(err) } {
		viewer.presenter.present(&viewer.renderer.frame) or { panic(err) }
	}
	size := viewer.context.window_size()
	viewer.context.begin()
	viewer.presenter.draw(mut viewer.context, gg.Rect{0, 0, size.width, size.height})
	if viewer.menu.open {
		viewer.draw_settings()
	} else if C.v3d_doom_can_look() != 0 && !viewer.mouse_look {
		viewer.context.draw_rect_filled(8, 8, 390, 24, gg.rgb(14, 17, 22))
		viewer.context.draw_text(15, 11,
			'P or left click fires   ·   Right click to look   ·   , Settings',
			size:  15
			color: gg.white
		)
	}
	viewer.context.end()
}

fn window_event(event &gg.Event, data voidptr) {
	mut viewer := unsafe { &WindowViewer(data) }
	match event.typ {
		.key_down {
			viewer.key_down(event.key_code, event.key_repeat)
		}
		.key_up {
			viewer.release_key(event.key_code)
		}
		.mouse_down {
			if viewer.menu.open {
				if event.mouse_button == .left {
					viewer.click_setting(event.mouse_x, event.mouse_y)
				}
			} else if event.mouse_button in [.left, .right] && C.v3d_doom_can_look() != 0 {
				viewer.set_mouse_look(true)
				if event.mouse_button == .left {
					viewer.buttons.mouse_fire(true)
				}
			}
		}
		.mouse_up {
			if event.mouse_button == .left {
				viewer.buttons.mouse_fire(false)
			}
		}
		.mouse_move {
			if viewer.mouse_look {
				viewer.renderer.mouse_look(event.mouse_dx, event.mouse_dy)
			}
		}
		.mouse_leave {
			if !sapp.mouse_locked() {
				viewer.set_mouse_look(false)
			}
		}
		.unfocused, .iconified, .suspended {
			viewer.release_input()
		}
		else {}
	}
}

fn (mut viewer WindowViewer) key_down(key gg.KeyCode, repeated bool) {
	if repeated || key in viewer.held {
		return
	}
	if key == .comma || (key == .escape && viewer.menu.open) {
		viewer.release_input()
		viewer.held[key] = 0
		viewer.menu.toggle()
		return
	}
	if viewer.menu.open {
		viewer.held[key] = 0
		menu_key := match key {
			.up { tui.KeyCode.up }
			.down { tui.KeyCode.down }
			.left { tui.KeyCode.left }
			.right { tui.KeyCode.right }
			.j { tui.KeyCode.j }
			.k { tui.KeyCode.k }
			.enter { tui.KeyCode.enter }
			.space { tui.KeyCode.space }
			.f { tui.KeyCode.f }
			else {
				if int(key) >= int(gg.KeyCode._1) && int(key) <= int(gg.KeyCode._9) {
					unsafe { tui.KeyCode(int(key)) }
				} else {
					tui.KeyCode.null
				}
			}
		}
		if viewer.menu.key(menu_key) {
			viewer.toggle_setting()
		}
		return
	}
	match key {
		.space { viewer.renderer.request_jump() }
		.j, .k {
			viewer.look_up = viewer.look_up || key == .k
			viewer.look_down = viewer.look_down || key == .j
			viewer.renderer.look(0, if key == .k { look_step } else { -look_step })
		}
		.period, .u {
			viewer.release_key(.j)
			viewer.release_key(.k)
			viewer.renderer.set_pitch(0)
			return
		}
		else {}
	}
	code := if key in [.j, .k] { u8(0) } else { doom_key_from_gg(key) }
	viewer.buttons.press(code)
	viewer.held[key] = code
}

fn (mut viewer WindowViewer) release_key(key gg.KeyCode) {
	code := viewer.held[key] or { return }
	viewer.held.delete(key)
	if key == .k {
		viewer.look_up = false
	} else if key == .j {
		viewer.look_down = false
	}
	viewer.buttons.release(code)
}

// Accept relative motion even if the backend cannot lock the pointer.
fn (mut viewer WindowViewer) set_mouse_look(enabled bool) {
	if !enabled {
		viewer.buttons.mouse_fire(false)
	}
	if viewer.mouse_look != enabled {
		viewer.mouse_look = enabled
		if sapp.isvalid() {
			sapp.lock_mouse(enabled)
		}
	}
}

fn (mut viewer WindowViewer) release_input() {
	viewer.set_mouse_look(false)
	for key in viewer.held.keys() {
		viewer.release_key(key)
	}
	viewer.renderer.clear_input()
}

const menu_header_height = 54
const menu_row_height = 29

fn (viewer &WindowViewer) settings_rect() gg.Rect {
	size := viewer.context.window_size()
	width := math.min(f32(370), f32(size.width))
	height := f32(menu_header_height + menu_row_height * settings_rows + 12)
	return gg.Rect{(size.width - width) / 2, math.max(f32(0), (size.height - height) / 2), width, height}
}

fn (mut viewer WindowViewer) draw_settings() {
	rect := viewer.settings_rect()
	x, y := int(rect.x), int(rect.y)
	viewer.context.draw_rect_filled(rect.x, rect.y, rect.width, rect.height, gg.rgb(22, 24, 30))
	viewer.context.draw_text(x + 14, y + 8, 'Settings', size: 21, color: gg.white)
	viewer.context.draw_text(x + 14, y + 34, 'J/K or ↑/↓ Select   Enter Change   ,/Esc Close',
		size:  14
		color: gg.rgb(190, 195, 205)
	)
	for row in 0 .. settings_rows {
		top := y + menu_header_height + row * menu_row_height
		if row == viewer.menu.selection {
			viewer.context.draw_rect_filled(rect.x + 8, top, rect.width - 16, menu_row_height,
				gg.rgb(58, 65, 78))
		}
		viewer.context.draw_text(x + 14, top + 5, viewer.renderer.settings.line(row),
			size:  16
			color: gg.white
		)
	}
}

fn (mut viewer WindowViewer) click_setting(x f32, y f32) {
	rect := viewer.settings_rect()
	top := rect.y + menu_header_height
	if x >= rect.x && x < rect.x + rect.width && y >= top && y < top + settings_rows * menu_row_height {
		viewer.menu.selection = int(y - top) / menu_row_height
		viewer.toggle_setting()
	}
}

fn (mut viewer WindowViewer) toggle_setting() {
	viewer.renderer.settings.toggle(viewer.menu.selection)
	viewer.renderer.refresh()
}

fn doom_key_from_gg(key gg.KeyCode) u8 {
	value := int(key)
	match key {
		.up { return C.KEY_UPARROW }
		.down { return C.KEY_DOWNARROW }
		.left { return C.KEY_LEFTARROW }
		.right { return C.KEY_RIGHTARROW }
		.enter { return C.KEY_ENTER }
		.escape { return C.KEY_ESCAPE }
		.tab { return C.KEY_TAB }
		.backspace { return C.KEY_BACKSPACE }
		.p, .left_control, .right_control { return C.KEY_FIRE }
		.left_shift, .right_shift { return C.KEY_RSHIFT }
		.left_alt, .right_alt { return C.KEY_LALT }
		.space { return C.KEY_USE }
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
	if value >= int(gg.KeyCode.a) && value <= int(gg.KeyCode.z) {
		return u8(value)
	}
	if value >= int(gg.KeyCode._0) && value <= int(gg.KeyCode._9) {
		return u8(value)
	}
	return 0
}
