module main

import math
import v3d

fn test_invalid_orientation_cannot_create_a_view() ! {
	eye := v3d.vec3(0, 0, 3)
	origin := v3d.Vec3{}
	bad := v3d.vec3(f32(math.nan()), 0, 0)
	lens := v3d.Lens{}
	mut frame := v3d.new_frame(8, 8)!
	for camera in [
		v3d.look_at(eye, bad, lens),
		v3d.look_at(eye, eye, lens),
		v3d.look_at_with_up(eye, origin, bad, lens),
		v3d.look_at_with_up(eye, origin, origin, lens),
		v3d.look_at_with_up(eye, origin, eye, lens),
	] {
		if _ := camera.ray(8, 8, 4, 4) { assert false }
		if _ := camera.frustum(8, 8) { assert false }
		frame.begin(camera, v3d.Color{}) or { continue }
		assert false
	}
}

fn test_checked_camera_construction() ! {
	origin := v3d.Vec3{}
	target := v3d.vec3(1, 2, 3)
	lens := v3d.Lens{}
	inf := v3d.vec3(0, f32(math.inf(1)), 0)
	if _ := v3d.look_at_checked(origin, origin, lens) { assert false }
	if _ := v3d.look_at_checked(inf, target, lens) { assert false }
	if _ := v3d.look_at_checked(origin, inf, lens) { assert false }
	if _ := v3d.look_at_checked(origin, target, v3d.Lens{near: 0}) { assert false }
	for up in [origin, inf, target, target.scale(-1e20)] {
		if _ := v3d.look_at_with_up_checked(origin, target, up, lens) { assert false }
	}
	vertical := v3d.look_at_checked(origin, v3d.vec3(0, 1, 0), lens)!
	assert vertical.forward().y > 0.999
	for size in [f32(1e-25), f32(1e25)] {
		camera := v3d.look_at_with_up_checked(origin, v3d.vec3(0, 1, 0), v3d.vec3(size, 0, 0), lens)!
		assert camera.up().x > 0.999
	}
}
