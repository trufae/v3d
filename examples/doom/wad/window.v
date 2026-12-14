module main

import gg
import v3d.ggframe

// The window renders the v3d scene and scales it to the window.
struct WindowViewer {
mut:
	renderer  DoomRenderer
	context   &gg.Context = unsafe { nil }
	presenter ggframe.Presenter
	held      map[gg.KeyCode]bool
}

fn play_window(mut renderer DoomRenderer) ! {
	mut viewer := &WindowViewer{
		renderer: renderer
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
	C.doomgeneric_Tick()
	if viewer.renderer.render() or { panic(err) } {
		viewer.presenter.present(&viewer.renderer.frame) or { panic(err) }
	}
	size := viewer.context.window_size()
	viewer.context.begin()
	viewer.presenter.draw(mut viewer.context, gg.Rect{0, 0, size.width, size.height})
	viewer.context.end()
}

fn window_event(event &gg.Event, data voidptr) {
	mut viewer := unsafe { &WindowViewer(data) }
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
		.unfocused, .iconified {
			for key, down in viewer.held {
				if down {
					code := doom_key_from_gg(key)
					if code != 0 {
						push_doom_key(code, false)
					}
				}
			}
			viewer.held.clear()
		}
		else {}
	}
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
		return u8(value - 32)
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
	for i in 0 .. width * height {
		pixel := unsafe { C.DG_ScreenBuffer[i] }
		viewer.rgb[i * 3] = u8(pixel >> 16)
		viewer.rgb[i * 3 + 1] = u8(pixel >> 8)
		viewer.rgb[i * 3 + 2] = u8(pixel)
	}
	viewer.presenter.present_rgb(viewer.rgb, width, height)!
}
