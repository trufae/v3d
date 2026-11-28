module main

import gg
import term.ui as tui
import time
import ui
import v3d.vui

struct VuiFlight {
mut:
	flight   DesktopFlight
	viewport vui.Presenter
	failure  ?IError
}

fn run_vui_flight() ! {
	mut app := &VuiFlight{ flight: new_desktop_flight(desktop_width, desktop_height, 'R')! }
	app.flight.draw(mut app.viewport, time.sys_mono_now())!
	mut window := ui.window(
		title:     'V3D Flight · V UI'
		resizable: true
		width:     desktop_window_width
		height:    desktop_window_height
		bg_color:  gg.black
		layout:    ui.column(
			widths:   [ui.stretch]
			heights:  [ui.stretch]
			children: [app.viewport.canvas('flight')]
		)
	)
	ui_event := window.ui.gg.config.event_fn
	window.ui.gg.config = gg.Config{
		...window.ui.gg.config
		swap_interval: 1
		event_fn:      fn [ui_event, mut app] (e &gg.Event, data voidptr) {
			ui_event(e, data)
			app.event(e, unsafe { &ui.Window(data) }) or {
				app.failure = err
				unsafe { &ui.Window(data) }.ui.gg.quit()
			}
		}
		update_fn:     fn [mut app] (_ f32, data voidptr) {
			mut window := unsafe { &ui.Window(data) }
			now := time.sys_mono_now()
			if app.flight.active() && app.flight.game.settings.begin_frame(now) {
				app.flight.draw(mut app.viewport, now) or {
					app.failure = err
					window.ui.gg.quit()
					return
				}
				window.ui.gg.refresh_ui()
			}
		}
	}
	window.ui.gg.window.swap_interval = window.ui.gg.config.swap_interval
	app.flight.game.last_tick = time.sys_mono_now()
	ui.run(window)
	if failure := app.failure {
		return failure
	}
}

fn (mut app VuiFlight) event(e &gg.Event, window &ui.Window) ! {
	match e.typ {
		.key_down {
			if !app.flight.hidden
				&& app.flight.key_down(vui_flight_key(e.key_code), e.key_repeat, time.sys_mono_now())! {
				window.ui.gg.quit()
			}
		}
		.key_up { app.flight.game.keys.up(vui_flight_key(e.key_code)) }
		.mouse_scroll { app.flight.scroll(e.scroll_x, e.scroll_y, e.modifiers & 1 != 0) }
		.unfocused { app.flight.game.keys.clear() }
		.iconified { app.flight.set_hidden(true) }
		.restored { app.flight.set_hidden(false) }
		else {}
	}
}

fn vui_flight_key(key gg.KeyCode) tui.KeyCode {
	return match key {
		.escape { .escape }
		.up { .up }
		.down { .down }
		.left { .left }
		.right { .right }
		.kp_add { .equal }
		.kp_subtract { .minus }
		else {
			code := int(key)
			if code >= int(gg.KeyCode.a) && code <= int(gg.KeyCode.z) {
				return unsafe { tui.KeyCode(code + 32) }
			}
			if code in [32, 44, 45, 61] || (code >= 48 && code <= 54) {
				return unsafe { tui.KeyCode(code) }
			}
			.null
		}
	}
}
