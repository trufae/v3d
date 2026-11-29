module main

import term.ui as tui
import time
import v3d.sdl

@[typedef]
struct C.SDL_GameController {}

@[typedef]
struct C.SDL_Joystick {}

fn C.SDL_InitSubSystem(flags u32) int
fn C.SDL_QuitSubSystem(flags u32)
fn C.SDL_NumJoysticks() int
fn C.SDL_GameControllerOpen(index int) &C.SDL_GameController
fn C.SDL_GameControllerClose(pad &C.SDL_GameController)
fn C.SDL_GameControllerGetJoystick(pad &C.SDL_GameController) &C.SDL_Joystick
fn C.SDL_JoystickInstanceID(joystick &C.SDL_Joystick) int

struct SdlFlightInput {
mut:
	pad    &C.SDL_GameController = unsafe { nil }
	pad_id int                   = -1
	held   map[i64]tui.KeyCode
}

fn (mut input SdlFlightInput) connect() {
	if input.pad != unsafe { nil } {
		return
	}
	for index in 0 .. C.SDL_NumJoysticks() {
		pad := C.SDL_GameControllerOpen(index)
		if pad != unsafe { nil } {
			input.pad = pad
			input.pad_id = C.SDL_JoystickInstanceID(C.SDL_GameControllerGetJoystick(pad))
			return
		}
	}
}

fn (mut input SdlFlightInput) disconnect() {
	if input.pad != unsafe { nil } {
		C.SDL_GameControllerClose(input.pad)
		input.pad = unsafe { nil }
		input.pad_id = -1
	}
}

fn (mut input SdlFlightInput) release(mut flight DesktopFlight, id i64) {
	code := input.held[id] or { return }
	input.held.delete(id)
	if code !in input.held.values() {
		flight.game.keys.up(code)
	}
}

fn (mut input SdlFlightInput) press(mut flight DesktopFlight, id i64, code tui.KeyCode, repeated bool) !bool {
	if flight.hidden || code == .null {
		return false
	}
	if repeated {
		if id !in input.held {
			return false
		}
		return flight.key_down(code, true, time.sys_mono_now())
	}
	already_held := code in input.held.values()
	input.held[id] = code
	return !already_held && flight.key_down(code, false, time.sys_mono_now())!
}

fn run_sdl_flight() ! {
	mut flight := new_desktop_flight(sdl_frame_width, sdl_frame_height, sdl_restart_label)!
	mut window := sdl.open_with_config('V3D Flight · SDL2', sdl_window_width, sdl_window_height,
		fullscreen: sdl_fullscreen
	)!
	defer { window.close() }
	mut input := SdlFlightInput{}
	has_controllers := C.SDL_InitSubSystem(C.SDL_INIT_GAMECONTROLLER) == 0
	defer {
		input.disconnect()
		if has_controllers {
			C.SDL_QuitSubSystem(C.SDL_INIT_GAMECONTROLLER)
		}
	}
	if has_controllers {
		input.connect()
	}
	now := time.sys_mono_now()
	flight.draw(mut window, now)!
	flight.game.settings.begin_frame(now)
	flight.game.last_tick = time.sys_mono_now()
	for {
		wait := flight.game.settings.frame_wait(time.sys_mono_now())
		timeout := if flight.active() {
			int((wait + time.millisecond - 1) / time.millisecond)
		} else {
			-1
		}
		event := window.wait_event(timeout)!
		match event.kind {
			.quit { return }
			.key_down {
				if input.press(mut flight, i64(event.key), sdl_flight_keys[event.key], event.repeated)! {
					return
				}
			}
			.key_up { input.release(mut flight, i64(event.key)) }
			.scroll { flight.scroll(f32(event.dx), f32(event.dy), event.shift) }
			.controller_down, .controller_up {
				if event.device == input.pad_id {
					// SDL keycodes are nonnegative. Use negative IDs for controller buttons.
					id := -1 - i64(event.button)
					if event.kind == .controller_down {
						mut code := sdl_flight_buttons[event.button]
						if !flight.game.menu_open {
							// The D-pad follows the direction of the plane's nose.
							code = match code {
								.up { tui.KeyCode.s }
								.down { tui.KeyCode.w }
								else { code }
							}
						}
						if input.press(mut flight, id, code, false)! {
							return
						}
					} else {
						input.release(mut flight, id)
					}
				}
			}
			.controller_added {
				if has_controllers {
					input.connect()
				}
			}
			.controller_removed {
				if event.device == input.pad_id {
					input.disconnect()
					for button, _ in sdl_flight_buttons {
						input.release(mut flight, -1 - i64(button))
					}
					input.connect()
				}
			}
			.focus_lost {
				input.held.clear()
				flight.game.keys.clear()
			}
			.minimized {
				input.held.clear()
				flight.set_hidden(true)
			}
			.restored {
				flight.set_hidden(false)
				window.repaint()!
			}
			.redraw { window.repaint()! }
			else {}
		}
		tick := time.sys_mono_now()
		if flight.active() && flight.game.settings.begin_frame(tick) {
			flight.draw(mut window, tick)!
		}
	}
}
