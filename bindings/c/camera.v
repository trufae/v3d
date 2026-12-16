module v3d_c

import math
import v3d

fn finite_vec(v v3d.Vec3) bool {
	return math.is_finite(v.x) && math.is_finite(v.y) && math.is_finite(v.z)
}

@[export: 'v3d_camera_validate']
fn camera_validate(c &CCamera) bool {
	if isnil(c) { return fail(.invalid_argument, 'missing camera') }
	c.camera() or { return fail(.invalid_argument, err.msg()) }
	return true
}

// A finite move can still overflow or round the target onto the eye.
fn (mut c CCamera) translate(delta v3d.Vec3) bool {
	next := CCamera{
		...c
		position: c.position + delta
		target: c.target + delta
	}
	if !camera_validate(&next) { return false }
	c = next
	return true
}

@[export: 'v3d_camera_move_local']
fn move_local(mut c CCamera, delta v3d.Vec3) bool {
	if isnil(&c) || !finite_vec(delta) { return fail(.invalid_argument, 'invalid camera movement') }
	view := c.camera() or { return fail(.invalid_argument, err.msg()) }
	return c.translate(view.local_delta(delta))
}

@[export: 'v3d_camera_turn']
fn turn(mut c CCamera, yaw f32, pitch f32) bool {
	if isnil(&c) || !math.is_finite(yaw) || !math.is_finite(pitch) {
		return fail(.invalid_argument, 'invalid camera turn')
	}
	mut view := c.camera() or { return fail(.invalid_argument, err.msg()) }
	view.turn(yaw, pitch)
	d := c.target - c.position
	distance := f32(math.sqrt(f64(d.x) * d.x + f64(d.y) * d.y + f64(d.z) * d.z))
	next := CCamera{
		...c
		target: c.position + view.forward().scale(distance)
		up: view.up()
	}
	if !camera_validate(&next) { return false }
	c = next
	return true
}

@[export: 'v3d_camera_bank']
fn bank(mut c CCamera, roll f32) bool {
	if isnil(&c) || !math.is_finite(roll) { return fail(.invalid_argument, 'invalid camera roll') }
	mut view := c.camera() or { return fail(.invalid_argument, err.msg()) }
	view.bank(roll)
	c.up = view.up()
	return true
}

@[export: 'v3d_frame_unproject']
fn unproject(frame &v3d.Frame, p v3d.Projection, mut out v3d.Vec3) bool {
	if !owns_frame(frame) { return false }
	if isnil(&out) { return fail(.invalid_argument, 'missing frame or output') }
	out = frame.unproject(p) or { return fail(.invalid_argument, 'invalid projection') }
	return true
}

@[export: 'v3d_camera_ray']
fn camera_ray(c &CCamera, width i32, height i32, x f32, y f32, mut out v3d.Ray) bool {
	if isnil(c) || isnil(&out) { return fail(.invalid_argument, 'missing camera or output') }
	view := c.camera() or { return fail(.invalid_argument, err.msg()) }
	out = view.ray(width, height, x, y) or { return fail(.invalid_argument, err.msg()) }
	return true
}

@[export: 'v3d_scene_raycast']
fn raycast(scene &CScene, ray &v3d.Ray, max_distance f32, mut out v3d.RaycastHit) bool {
	if !owns_scene(scene) { return false }
	if isnil(ray) || isnil(&out) || !finite_vec(ray.origin)
		|| ray.direction.normalized() == (v3d.Vec3{}) || !math.is_finite(max_distance) || max_distance <= 0 {
		return fail(.invalid_argument, 'invalid ray query')
	}
	out = scene.data.raycast(*ray, max_distance) or { return fail(.not_found, 'ray missed') }
	return true
}
