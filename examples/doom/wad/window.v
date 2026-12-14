module main

import gg
import math
import sokol.sapp
import term.ui as tui
import v3d.ggframe

// The window renders the v3d scene and scales it to the window.
struct WindowViewer {
mut:
	renderer  DoomRenderer
	context   &gg.Context = unsafe { nil }
	presenter ggframe.Presenter
	held      map[gg.KeyCode]u8
	menu      DoomMenu
	look_up   bool
	look_down bool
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
	viewer.presenter.release(mut viewer.context)
}

fn window_draw(data voidptr) {
	mut viewer := unsafe { &WindowViewer(data) }
	if !viewer.menu.paused {
		viewer.renderer.look(0, look_step * f32(int(viewer.look_up) - int(viewer.look_down)))
		viewer.renderer.tick()
	}
	if sapp.mouse_locked() && C.v3d_doom_can_look() == 0 {
		sapp.lock_mouse(false)
	}
	if viewer.renderer.render() or { panic(err) } {
		viewer.presenter.present(&viewer.renderer.frame) or { panic(err) }
	}
	size := viewer.context.window_size()
	viewer.context.begin()
	viewer.presenter.draw(mut viewer.context, gg.Rect{0, 0, size.width, size.height})
	if viewer.menu.open {
		viewer.draw_settings()
	} else if C.v3d_doom_can_look() != 0 && !sapp.mouse_locked() {
		viewer.context.draw_rect_filled(8, 8, 252, 24, gg.rgb(14, 17, 22))
		viewer.context.draw_text(15, 11, 'Click for mouse look   ·   , Settings',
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
			if event.mouse_button == .left {
				if viewer.menu.open {
					viewer.click_setting(event.mouse_x, event.mouse_y)
				} else if C.v3d_doom_can_look() != 0 && !sapp.mouse_locked() {
					sapp.lock_mouse(true)
				}
			}
		}
		.mouse_move {
			if sapp.mouse_locked() && !viewer.menu.open {
				viewer.renderer.look(event.mouse_dx * 4.2, -event.mouse_dy * 0.0032)
			}
		}
		.unfocused, .iconified {
			viewer.release_input()
			sapp.lock_mouse(false)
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
		sapp.lock_mouse(false)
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
		.u { viewer.renderer.set_pitch(0) }
		else {}
	}
	code := if key in [.j, .k, .u] { u8(0) } else { doom_key_from_gg(key) }
	if code != 0 && !viewer.held.values().contains(code) {
		push_doom_key(code, true)
	}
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
	if code != 0 && !viewer.held.values().contains(code) {
		push_doom_key(code, false)
	}
}

fn (mut viewer WindowViewer) release_input() {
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
		.left_control, .right_control { return C.KEY_FIRE }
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

// BlitViewer keeps the original path: Doom renders and the host copies its buffer.
struct BlitViewer {
mut:
	context   &gg.Context = unsafe { nil }
	presenter ggframe.Presenter
	rgb       []u8
	held      map[gg.KeyCode]bool
}

fn play_blit() ! {
	mut viewer := &BlitViewer{
		rgb: []u8{len: int(C.DOOMGENERIC_RESX) * int(C.DOOMGENERIC_RESY) * 3}
	}
	viewer.context = gg.new_context(
		width:         960
		height:        600
		create_window: true
		window_title:  'Doom · framebuffer'
		bg_color:      gg.black
		user_data:     viewer
		cleanup_fn:    blit_cleanup
		frame_fn:      blit_draw
		event_fn:      blit_event
	)
	viewer.context.run()
}

fn blit_cleanup(data voidptr) {
	mut viewer := unsafe { &BlitViewer(data) }
	viewer.presenter.release(mut viewer.context)
}

fn blit_draw(data voidptr) {
	mut viewer := unsafe { &BlitViewer(data) }
	C.doomgeneric_Tick()
	stage_framebuffer(mut viewer) or { panic(err) }
	size := viewer.context.window_size()
	viewer.context.begin()
	viewer.presenter.draw(mut viewer.context, gg.Rect{0, 0, size.width, size.height})
	viewer.context.end()
}

fn blit_event(event &gg.Event, data voidptr) {
	mut viewer := unsafe { &BlitViewer(data) }
	match event.typ {
		.key_down, .key_up {
			down := event.typ == .key_down
			if viewer.held[event.key_code] == down {
				return
			}
			viewer.held[event.key_code] = down
			code := doom_key_from_gg(event.key_code)
			if code != 0 {
				push_doom_key(code, down)
			}
		}
		.unfocused, .iconified { viewer.held.clear() }
		else {}
	}
}

// stage_framebuffer converts Doom's ARGB pixels to the presenter's RGB layout.
fn stage_framebuffer(mut viewer BlitViewer) ! {
	width := int(C.DOOMGENERIC_RESX)
	height := int(C.DOOMGENERIC_RESY)
	read_framebuffer(mut viewer.rgb)
	viewer.presenter.present_rgb(viewer.rgb, width, height)!
}
