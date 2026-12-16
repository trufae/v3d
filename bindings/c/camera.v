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

@[export: 'v3d_frame_unproject']
fn unproject(frame &v3d.Frame, p v3d.Projection, mut out v3d.Vec3) bool {
	if isnil(frame) || isnil(&out) { return fail(.invalid_argument, 'missing frame or output') }
	out = frame.unproject(p) or { return fail(.invalid_argument, 'invalid projection') }
	return true
}

@[export: 'v3d_camera_ray']
fn camera_ray(c &CCamera, width i32, height i32, x f32, y f32, mut out v3d.Ray) bool {
	if isnil(c) || isnil(&out) { return fail(.invalid_argument, 'missing camera or output') }
	out = c.camera().ray(width, height, x, y) or { return fail(.invalid_argument, err.msg()) }
	return true
}

@[export: 'v3d_scene_raycast']
fn raycast(scene &CScene, ray &v3d.Ray, max_distance f32, mut out v3d.RaycastHit) bool {
	if isnil(scene) || isnil(ray) || isnil(&out) || !finite_vec(ray.origin)
		|| ray.direction.normalized() == (v3d.Vec3{}) || !math.is_finite(max_distance) || max_distance <= 0 {
		return fail(.invalid_argument, 'invalid ray query')
	}
	out = scene.data.raycast(*ray, max_distance) or { return fail(.not_found, 'ray missed') }
	return true
}
