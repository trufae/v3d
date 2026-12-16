module v3d_c

import math
import v3d

fn finite_vec(v v3d.Vec3) bool {
	return math.is_finite(v.x) && math.is_finite(v.y) && math.is_finite(v.z)
}

fn (mut c CCamera) translate(delta v3d.Vec3) {
	c.position = c.position + delta
	c.target = c.target + delta
}

@[export: 'v3d_camera_move_local']
fn move_local(mut c CCamera, delta v3d.Vec3) bool {
	if isnil(&c) || !finite_vec(delta) { return fail(.invalid_argument, 'invalid camera movement') }
	c.translate(c.camera().local_delta(delta))
	return true
}

@[export: 'v3d_camera_turn']
fn turn(mut c CCamera, yaw f32, pitch f32) bool {
	if isnil(&c) || !math.is_finite(yaw) || !math.is_finite(pitch) {
		return fail(.invalid_argument, 'invalid camera turn')
	}
	mut view := c.camera()
	view.turn(yaw, pitch)
	distance := (c.target - c.position).length()
	c.target = c.position + view.forward().scale(if distance > 0 { distance } else { f32(1) })
	c.up = view.up()
	return true
}

@[export: 'v3d_camera_bank']
fn bank(mut c CCamera, roll f32) bool {
	if isnil(&c) || !math.is_finite(roll) { return fail(.invalid_argument, 'invalid camera roll') }
	mut view := c.camera()
	view.bank(roll)
	c.up = view.up()
	return true
}
