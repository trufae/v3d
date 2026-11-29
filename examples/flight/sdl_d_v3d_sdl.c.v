module main

import math
import os
import term.ui as tui
import time
import v3d.sdl

@[typedef]
struct C.SDL_GameController {}

@[typedef]
struct C.SDL_Joystick {}

fn C.SDL_InitSubSystem(flags u32) int
fn C.SDL_QuitSubSystem(flags u32)
fn C.SDL_SetHint(name &char, value &char) int
fn C.SDL_NumJoysticks() int
fn C.SDL_IsGameController(index int) int
fn C.SDL_GameControllerAddMapping(mapping &char) int
fn C.SDL_GameControllerOpen(index int) &C.SDL_GameController
fn C.SDL_GameControllerClose(pad &C.SDL_GameController)
fn C.SDL_GameControllerGetJoystick(pad &C.SDL_GameController) &C.SDL_Joystick
fn C.SDL_JoystickGetDeviceInstanceID(index int) int
fn C.SDL_JoystickInstanceID(joystick &C.SDL_Joystick) int

struct SdlFlightInput {
mut:
	pads map[int]&C.SDL_GameController
	held map[i64]tui.KeyCode
}

fn (mut input SdlFlightInput) connect(index int) {
	if C.SDL_IsGameController(index) == 0 || C.SDL_JoystickGetDeviceInstanceID(index) in input.pads {
		return
	}
	pad := C.SDL_GameControllerOpen(index)
	if pad != unsafe { nil } {
		input.pads[C.SDL_JoystickInstanceID(C.SDL_GameControllerGetJoystick(pad))] = pad
	}
}

fn (mut input SdlFlightInput) disconnect(mut flight DesktopFlight, device int) {
	pad := input.pads[device] or { return }
	C.SDL_GameControllerClose(pad)
	input.pads.delete(device)
	for id in input.held.keys() {
		if id >> 32 == i64(device) + 1 {
			input.release(mut flight, id)
		}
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
	if id in input.held {
		return false
	}
	already_held := code in input.held.values()
	input.held[id] = code
	return !already_held && flight.key_down(code, false, time.sys_mono_now())!
}

fn (mut input SdlFlightInput) controller_control(mut flight DesktopFlight, device int, control int, code tui.KeyCode, down bool) !bool {
	// SDL keycodes occupy the lower 32 bits. Each controller has its own range.
	id := ((i64(device) + 1) << 32) | i64(control)
	if !down {
		input.release(mut flight, id)
		return false
	}
	key := if flight.game.menu_open {
		if code == .space { tui.KeyCode.escape } else { code }
	} else {
		// Pressing up on the controller raises the plane's nose.
		match code {
			.up { tui.KeyCode.s }
			.down { tui.KeyCode.w }
			else { code }
		}
	}
	return input.press(mut flight, id, key, false)
}

fn (mut input SdlFlightInput) controller_axis(mut flight DesktopFlight, event sdl.Event) ! {
	if event.axis !in [int(C.SDL_CONTROLLER_AXIS_LEFTX), int(C.SDL_CONTROLLER_AXIS_LEFTY)] {
		return
	}
	horizontal := event.axis == C.SDL_CONTROLLER_AXIS_LEFTX
	negative := if horizontal { tui.KeyCode.left } else { tui.KeyCode.up }
	positive := if horizontal { tui.KeyCode.right } else { tui.KeyCode.down }
	// Each axis direction gets an ID outside the range of SDL button numbers.
	control := 256 + event.axis * 2
	deadzone := 16000
	input.controller_control(mut flight, event.device, control, negative, event.value < -deadzone)!
	input.controller_control(mut flight, event.device, control + 1, positive, event.value > deadzone)!
}

fn (mut input SdlFlightInput) handle_event(mut flight DesktopFlight, event sdl.Event) !bool {
	match event.kind {
		.quit { return true }
		.key_down {
			return input.press(mut flight, i64(event.key), sdl_flight_keys[event.key], event.repeated)
		}
		.key_up { input.release(mut flight, i64(event.key)) }
		.scroll { flight.scroll(f32(event.dx), f32(event.dy), event.shift) }
		.controller_down, .controller_up {
			if event.device in input.pads {
				return input.controller_control(mut flight, event.device, event.button,
					sdl_flight_buttons[event.button], event.kind == .controller_down)
			}
		}
		.controller_axis {
			if event.device in input.pads {
				input.controller_axis(mut flight, event)!
			}
		}
		.controller_added { input.connect(event.device) }
		.controller_removed { input.disconnect(mut flight, event.device) }
		.focus_lost {
			input.held.clear()
			flight.game.keys.clear()
		}
		.minimized {
			input.held.clear()
			flight.set_hidden(true)
		}
		.restored { flight.set_hidden(false) }
		else {}
	}
	return false
}

fn run_sdl_flight() ! {
	mut flight := new_desktop_flight(sdl_frame_width, sdl_frame_height, sdl_restart_label)!
	mut window := sdl.open_with_config('V3D Flight · SDL2', sdl_window_width, sdl_window_height,
		fullscreen: sdl_fullscreen
	)!
	defer { window.close() }
	mut input := SdlFlightInput{}
	if os.user_os() == 'linux' {
		// Other handhelds share this SDL GUID. Check the stock Bubble's board name.
		model := os.read_file('/proc/device-tree/model') or { '' }
		if model.trim('\x00') == 'GameKiddy GKD Geek' {
			C.SDL_GameControllerAddMapping(sdl_bubble_mapping.str)
		}
	}
	$if v3d_handheld ? {
		// Some console video drivers do not report keyboard focus.
		C.SDL_SetHint(c'SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS', c'1')
	}
	has_controllers := C.SDL_InitSubSystem(C.SDL_INIT_GAMECONTROLLER) == 0
	defer {
		for _, pad in input.pads {
			C.SDL_GameControllerClose(pad)
		}
		if has_controllers {
			C.SDL_QuitSubSystem(C.SDL_INIT_GAMECONTROLLER)
		}
	}
	if has_controllers {
		for index in 0 .. C.SDL_NumJoysticks() {
			input.connect(index)
		}
	}
	now := time.sys_mono_now()
	flight.draw(mut window, now)!
	flight.game.settings.begin_frame(now)
	flight.game.last_tick = time.sys_mono_now()
	for {
		// Drain queued input before rendering. Keep pumping even while the menu is idle.
		mut repaint := false
		for _ in 0 .. 128 {
			event := window.poll_event() or { break }
			if input.handle_event(mut flight, event)! {
				return
			}
			repaint = repaint || event.kind in [.restored, .redraw]
		}
		tick := time.sys_mono_now()
		if flight.active() && flight.game.settings.begin_frame(tick) {
			flight.draw(mut window, tick)!
		} else if repaint && !flight.hidden {
			window.repaint()!
		}
		wait := if flight.active() {
			math.min(flight.game.settings.frame_wait(time.sys_mono_now()), 10 * time.millisecond)
		} else {
			10 * time.millisecond
		}
		if wait > 0 {
			time.sleep(wait)
		}
	}
}
