module main

import math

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
