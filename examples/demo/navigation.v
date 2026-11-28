module demo

import math
import v3d

const walk_speed = f32(4)
const look_speed = f32(1.6)
const camera_half_extents = v3d.Vec3{0.25, 0.25, 0.25}
const jump_gravity = f32(18)
const jump_speed = f32(5.4)

@[params]
pub struct CameraSpeeds {
pub:
	forward_speed f32 = walk_speed
	yaw_speed     f32 = look_speed
}

// move_camera takes sideways, vertical, and forward input plus yaw and pitch.
pub fn move_camera(scene &v3d.Scene, mut camera v3d.Camera, movement v3d.Vec3, yaw f32, pitch f32, dt f32, speeds CameraSpeeds) {
	camera.turn(yaw * speeds.yaw_speed * dt, pitch * look_speed * dt)
	if movement != (v3d.Vec3{}) {
		// Project world up onto the camera basis so altitude input works at any pitch.
		up := movement.y * camera.up().y
		forward_from_rise := movement.y * camera.forward().y
		local := v3d.vec3(movement.x, up, movement.z + forward_from_rise)
		velocity := v3d.vec3(walk_speed * local.x, walk_speed * local.y,
			speeds.forward_speed * movement.z + walk_speed * forward_from_rise)
		scene.move_camera(mut camera, velocity.scale(dt / math.max(f32(1), local.length())),
			camera_half_extents)
	}
}

pub struct CameraJump {
mut:
	height   f32
	velocity f32
}

pub fn (mut jump CameraJump) start() {
	if !jump.active() {
		jump.velocity = jump_speed
	}
}

pub fn (jump CameraJump) active() bool {
	return jump.height != 0 || jump.velocity != 0
}

// advance adds a jump arc to the free camera's current movement.
pub fn (mut jump CameraJump) advance(scene &v3d.Scene, mut camera v3d.Camera, dt f32) {
	if !jump.active() || dt <= 0 {
		return
	}
	delta := math.max(-jump.height, (jump.velocity - 0.5 * jump_gravity * dt) * dt)
	jump.velocity -= jump_gravity * dt
	if delta == 0 {
		if jump.height == 0 {
			jump.velocity = 0
		}
		return
	}
	if hit := scene.sweep(camera.position, v3d.vec3(0, delta, 0), camera_half_extents) {
		if !hit.started_inside {
			distance := math.max(f32(0), math.abs(delta) * hit.fraction - 0.0001)
			step := if delta > 0 { distance } else { -distance }
			camera.position = camera.position + v3d.vec3(0, step, 0)
			jump.height += step
		}
		if delta < 0 || hit.started_inside {
			jump = CameraJump{}
		} else {
			jump.velocity = 0
		}
		return
	}
	camera.position = camera.position + v3d.vec3(0, delta, 0)
	jump.height += delta
	if jump.height == 0 {
		jump.velocity = 0
	}
}
