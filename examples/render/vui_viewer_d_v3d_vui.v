module main

import gg
import ui
import v3d.vui

struct VuiViewer {
mut:
	viewer   DesktopViewer
	viewport vui.Presenter
	failure  ?IError
}

fn run_vui_viewer(seconds f64) ! {
	mut app := &VuiViewer{ viewer: desktop_viewer(seconds)! }
	app.viewer.present(mut app.viewport)!
	mut window := ui.window(
		title:    'V3D · V UI · ${desktop_controls}'
		width:    960
		height:   640
		bg_color: gg.black
		layout:   ui.column(
			widths:   [ui.stretch]
			heights:  [ui.stretch]
			children: [app.viewport.canvas('scene')]
		)
	)
	// Keep V UI's event handling and also receive key releases from gg.
	ui_event := window.ui.gg.config.event_fn
	window.ui.gg.config = gg.Config{
		...window.ui.gg.config
		swap_interval: 60 / desktop_fps
		event_fn:      fn [ui_event, mut app] (e &gg.Event, data voidptr) {
			ui_event(e, data)
			app.event(e, unsafe { &ui.Window(data) })
		}
		update_fn:     fn [mut app] (_ f32, data voidptr) {
			mut window := unsafe { &ui.Window(data) }
			if app.viewer.active() {
				app.viewer.advance()
				app.viewer.present(mut app.viewport) or {
					app.failure = err
					window.ui.gg.quit()
					return
				}
				if app.viewer.active() {
					window.ui.gg.refresh_ui()
				}
			}
		}
	}
	window.ui.gg.window.swap_interval = window.ui.gg.config.swap_interval
	app.viewer.clock.restart()
	ui.run(window)
	if failure := app.failure {
		return failure
	}
}

fn (mut app VuiViewer) event(e &gg.Event, window &ui.Window) {
	match e.typ {
		.key_down {
			if e.key_code == .escape {
				window.ui.gg.quit()
			} else {
				app.viewer.key_down(vui_viewer_key(e.key_code), e.key_repeat)
			}
		}
		.key_up { app.viewer.keys.delete(vui_viewer_key(e.key_code)) }
		.mouse_move {
			if e.mouse_button == .left {
				app.viewer.drag(e.mouse_dx, e.mouse_dy)
			}
		}
		.unfocused { app.viewer.clear_input() }
		.iconified { app.viewer.set_hidden(true) }
		.restored { app.viewer.set_hidden(false) }
		else {}
	}
}

fn vui_viewer_key(key gg.KeyCode) ViewerKey {
	return match key {
		.w { .w }
		.s { .s }
		.a { .a }
		.d { .d }
		.q { .q }
		.e { .e }
		.n { .n }
		.p { .p }
		.j { .j }
		.k { .k }
		.left { .left }
		.right { .right }
		.up { .up }
		.down { .down }
		.space { .space }
		.t { .t }
		else { .none }
	}
}
