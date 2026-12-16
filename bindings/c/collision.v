module v3d_c

import v3d

@[export: 'v3d_scene_set_collider']
fn set_collider(mut scene CScene, id u32, bounds &v3d.Aabb) bool {
	i := object_index(scene, id) or { return false }
	if isnil(bounds) {
		scene.data.objects[i].collider = none
	} else {
		if !bounds.overlaps(*bounds) { return fail(.invalid_argument, 'expected finite bounds with positive volume') }
		scene.data.objects[i].collider = *bounds
	}
	return true
}

@[export: 'v3d_scene_collision_bounds']
fn collision_bounds(scene &CScene, id u32, mut out v3d.Aabb) bool {
	if isnil(&out) { return fail(.invalid_argument, 'missing bounds output') }
	i := object_index(scene, id) or { return false }
	out = scene.data.objects[i].collision_bounds() or { return fail(.not_found, 'no collision bounds') }
	return true
}

fn valid_sweep(start v3d.Vec3, delta v3d.Vec3, half v3d.Vec3) bool {
	return finite_vec(start) && finite_vec(delta) && finite_vec(half)
		&& half.x >= 0 && half.y >= 0 && half.z >= 0
}

@[export: 'v3d_scene_sweep']
fn sweep(scene &CScene, start v3d.Vec3, delta v3d.Vec3, half v3d.Vec3, mut out v3d.Collision) bool {
	if !owns_scene(scene) { return false }
	if isnil(&out) || !valid_sweep(start, delta, half) {
		return fail(.invalid_argument, 'invalid sweep')
	}
	out = scene.data.sweep(start, delta, half) or { return fail(.not_found, 'no collision') }
	return true
}

@[export: 'v3d_scene_move_camera']
fn move_camera(scene &CScene, mut c CCamera, delta v3d.Vec3, half v3d.Vec3, mut out v3d.Collision) bool {
	if !owns_scene(scene) { return false }
	if isnil(&c) || isnil(&out) || !valid_sweep(c.position, delta, half) {
		return fail(.invalid_argument, 'invalid camera sweep')
	}
	mut view := c.camera() or { return fail(.invalid_argument, err.msg()) }
	hit := scene.data.move_camera(mut view, delta, half)
	if !c.translate(view.position - c.position) { return false }
	out = hit or { return fail(.not_found, 'no collision') }
	return true
}
