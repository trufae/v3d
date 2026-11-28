module main

import time
import v3d.sdl

fn run_sdl_viewer(seconds f64) ! {
	mut viewer := desktop_viewer(seconds)!
	mut window := sdl.open('V3D · SDL2 · ${desktop_controls}', 960, 640)!
	defer { window.close() }
	viewer.present(mut window)!
	viewer.clock.restart()
	mut next_frame := time.sys_mono_now()
	for {
		now := time.sys_mono_now()
		mut timeout := -1
		if viewer.active() {
			remaining := if now < next_frame { next_frame - now } else { u64(0) }
			timeout = int((remaining + u64(time.millisecond) - 1) / u64(time.millisecond))
		}
		event := window.wait_event(timeout)!
		match event.kind {
			.quit { return }
			.key_down {
				if event.key == C.SDLK_ESCAPE {
					return
				}
				viewer.key_down(sdl_viewer_key(event.key), event.repeated)
			}
			.key_up { viewer.keys.delete(sdl_viewer_key(event.key)) }
			.drag { viewer.drag(event.dx, event.dy) }
			.focus_lost { viewer.clear_input() }
			.minimized { viewer.set_hidden(true) }
			.restored {
				viewer.set_hidden(false)
				window.repaint()!
			}
			.redraw { window.repaint()! }
			else {}
		}
		tick := time.sys_mono_now()
		if viewer.active() && tick >= next_frame {
			viewer.advance()
			viewer.present(mut window)!
			next_frame = tick + u64(time.second) / desktop_fps
		}
	}
}

fn sdl_viewer_key(key int) ViewerKey {
	return match key {
		C.SDLK_w { .w }
		C.SDLK_s { .s }
		C.SDLK_a { .a }
		C.SDLK_d { .d }
		C.SDLK_q { .q }
		C.SDLK_e { .e }
		C.SDLK_n { .n }
		C.SDLK_p { .p }
		C.SDLK_j { .j }
		C.SDLK_k { .k }
		C.SDLK_LEFT { .left }
		C.SDLK_RIGHT { .right }
		C.SDLK_UP { .up }
		C.SDLK_DOWN { .down }
		C.SDLK_SPACE { .space }
		C.SDLK_t { .t }
		else { .none }
	}
}
