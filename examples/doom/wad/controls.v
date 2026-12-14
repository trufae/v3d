module main

import math
import term.ui as tui
import time

const look_step = f32(0.045)
const pitch_limit = f32(math.pi / 2)

fn C.v3d_doom_can_look() int

fn C.v3d_doom_mouse_turn(delta i32)

fn C.v3d_doom_jump()

fn (mut renderer DoomRenderer) look(dx f32, pitch f32) {
	if C.v3d_doom_can_look() == 0 {
		return
	}
	renderer.look_yaw += dx
	renderer.set_pitch(renderer.look_pitch + pitch)
}

fn (mut renderer DoomRenderer) set_pitch(pitch f32) {
	clamped := math.clamp(pitch, -pitch_limit, pitch_limit)
	if clamped != renderer.look_pitch {
		renderer.look_pitch = clamped
		renderer.refresh()
	}
}

fn (mut renderer DoomRenderer) request_jump() {
	$if !v3d_doom_no_jump ? {
		renderer.jump_pending = renderer.settings.jump
	}
}

fn (mut renderer DoomRenderer) tick() {
	yaw := i32(math.clamp(renderer.look_yaw, f32(-1600), f32(1600)))
	C.v3d_doom_mouse_turn(yaw)
	renderer.look_yaw -= f32(yaw)
	$if !v3d_doom_no_jump ? {
		if renderer.jump_pending && renderer.settings.jump {
			C.v3d_doom_jump()
		}
		renderer.jump_pending = false
	}
	C.doomgeneric_Tick()
	if C.v3d_doom_can_look() == 0 {
		renderer.look_yaw = 0
	}
}

fn (mut renderer DoomRenderer) clear_input() {
	renderer.look_yaw = 0
	renderer.jump_pending = false
}

// HeldKey remembers when a key was last seen and whether the terminal repeated it.
struct HeldKey {
	code u8
	look bool
mut:
	last     u64
	repeated bool
}

struct DoomInput {
mut:
	held map[tui.KeyCode]HeldKey
}

fn doom_key_code(code tui.KeyCode) u8 {
	value := int(code)
	match code {
		.up { return C.KEY_UPARROW }
		.down { return C.KEY_DOWNARROW }
		.left { return C.KEY_LEFTARROW }
		.right { return C.KEY_RIGHTARROW }
		.enter { return C.KEY_ENTER }
		.escape { return C.KEY_ESCAPE }
		.tab { return C.KEY_TAB }
		.backspace { return C.KEY_BACKSPACE }
		.space { return C.KEY_USE }
		.f { return C.KEY_FIRE }
		.r { return C.KEY_RSHIFT }
		.minus { return C.KEY_MINUS }
		.equal, .plus { return C.KEY_EQUALS }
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
	if value >= int(tui.KeyCode.a) && value <= int(tui.KeyCode.z) {
		return u8(value)
	}
	if value >= int(tui.KeyCode._0) && value <= int(tui.KeyCode._9) {
		return u8(value)
	}
	return 0
}

// Keep physical keys separate so releasing W cannot release a held Up arrow.
fn (mut input DoomInput) hold_key(mut renderer DoomRenderer, key tui.KeyCode, now u64) {
	if input.remember_repeat(key, now) {
		return
	}
	match key {
		.space { renderer.request_jump() }
		.j, .k { renderer.look(0, if key == .k { look_step } else { -look_step }) }
		.u { renderer.set_pitch(0) }
		else {}
	}
	code := if key in [.m, .j, .k, .u] { u8(0) } else { doom_key_code(key) }
	if code != 0 && !input.code_held(code) {
		push_doom_key(code, true)
	}
	input.held[key] = HeldKey{ code: code, look: key in [.j, .k], last: now }
}

fn (mut input DoomInput) remember_repeat(key tui.KeyCode, now u64) bool {
	if mut held := input.held[key] {
		held.last = now
		held.repeated = true
		input.held[key] = held
		return true
	}
	return false
}

fn (input &DoomInput) code_held(code u8) bool {
	for _, held in input.held {
		if held.code == code {
			return true
		}
	}
	return false
}

fn (mut input DoomInput) release_key(key tui.KeyCode) {
	held := input.held[key] or { return }
	input.held.delete(key)
	if held.code != 0 && !input.code_held(held.code) {
		push_doom_key(held.code, false)
	}
}

// Legacy terminals report repeats only for the last key. Expire each key on
// its own timer; refreshing every key with every repeat leaves chords stuck.
fn (mut input DoomInput) release_stale_keys(now u64, releases bool) {
	if releases {
		return
	}
	for key in input.held.keys() {
		held := input.held[key]
		window := if held.repeated { 150 * time.millisecond } else { 650 * time.millisecond }
		if now - held.last > window {
			input.release_key(key)
		}
	}
}

fn (mut input DoomInput) clear(mut renderer DoomRenderer) {
	for key in input.held.keys() {
		input.release_key(key)
	}
	renderer.clear_input()
}

fn (mut input DoomInput) suppress(mut renderer DoomRenderer) {
	for key in input.held.keys() {
		held := input.held[key]
		input.release_key(key)
		input.held[key] = HeldKey{ ...held, code: 0, look: false }
	}
	renderer.clear_input()
}

fn (input &DoomInput) look(mut renderer DoomRenderer, releases bool) {
	// Legacy terminals infer a sustained look from repeated key presses.
	up := input.held[.k] or { HeldKey{} }
	down := input.held[.j] or { HeldKey{} }
	renderer.look(0, look_step * f32(int(up.look && (releases || up.repeated)) -
		int(down.look && (releases || down.repeated))))
}
