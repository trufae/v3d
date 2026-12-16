module main

import math
import v3d

fn wall(id u32, position v3d.Vec3) v3d.Object {
	mesh := v3d.box(v3d.vec3(10, 6, 0.5))
	return v3d.Object{
		id:        id
		mesh:      mesh
		collider:  mesh.bounds()
		transform: v3d.Transform{ position: position }
	}
}

fn test_sweep_hits_nearest_at_high_speed_and_honors_body_extent() {
	scene := v3d.Scene{ objects: [wall(1, v3d.vec3(0, 0, -20)), wall(2, v3d.vec3(0, 0, -4))] }
	start := v3d.Vec3{}
	delta := v3d.vec3(0, 0, -2000)
	half := v3d.vec3(0.25, 0.25, 0.25)
	hit := scene.sweep(start, delta, half) or { panic('fast movement tunneled through wall') }
	assert hit.object_id == 2
	assert math.abs(hit.fraction * 2000 - 3.5) < 1e-4
	assert hit.normal.z == 1
	assert !hit.started_inside
	assert scene.sweep(v3d.vec3(0, 4, 0), delta, half) == none
}

fn test_camera_moves_freely_and_slides_against_wall() {
	scene := v3d.Scene{ objects: [wall(2, v3d.vec3(0, 0, -4))] }
	mut camera := v3d.Camera{}
	half := v3d.vec3(0.25, 0.25, 0.25)
	hit := scene.move_camera(mut camera, v3d.vec3(3, 0, 10), half) or { panic('expected wall contact') }
	assert hit.object_id == 2
	assert math.abs(camera.position.x - 3) < 1e-4
	assert camera.position.z > -3.5 && camera.position.z < -3.499
	assert scene.move_camera(mut camera, v3d.vec3(0, 0, -1), half) == none
	assert camera.position.z > -2.501
	camera.position = v3d.vec3(0, 0, -4)
	overlap := scene.move_camera(mut camera, v3d.vec3(0, 0, -2), half) or { panic('expected overlap') }
	assert overlap.started_inside && camera.position.z == -4

	mut free := v3d.Camera{}
	free.turn(f32(math.pi / 2), 0)
	free.move_local(v3d.vec3(0, 1, 2))
	assert math.abs(free.position.x - 2) < 1e-5
	assert free.position.y == 1 && math.abs(free.position.z) < 1e-5
}

fn test_transformed_collider_contact_and_tangency() {
	shape := v3d.aabb(v3d.vec3(1, 0.5, 0.25), v3d.vec3(-1, -0.5, -0.25))
	assert shape.overlaps(shape)
	assert !shape.overlaps(v3d.aabb(v3d.vec3(1, 0, 0), v3d.vec3(2, 1, 1)))
	scene := v3d.Scene{
		objects: [v3d.Object{
			id:        3
			collider:  shape
			transform: v3d.Transform{
				position: v3d.vec3(1, 0, 0)
				rotation: v3d.vec3(0, f32(math.pi / 2), 0)
				scale:    2
			}
		}]
	}
	world := scene.objects[0].collision_bounds() or { panic('missing world-space bounds') }
	assert math.abs(world.min.x - 0.5) < 1e-5 && math.abs(world.max.z - 2) < 1e-5
	start := v3d.vec3(-2, 0, 0)
	delta := v3d.vec3(5, 0, 0)
	hit := scene.sweep(start, delta, v3d.Vec3{}) or { panic('missing transformed box') }
	assert hit.object_id == 3 && hit.normal.x == -1
	assert math.abs(hit.fraction - 0.5) < 1e-5
	assert scene.sweep(v3d.vec3(-2, 1, 0), delta, v3d.Vec3{}) == none
}

fn test_axis_aligned_collider_with_negative_scale() {
	object := v3d.Object{
		collider:  v3d.aabb(v3d.vec3(-2, 1, 0), v3d.vec3(1, 3, 4))
		transform: v3d.Transform{ position: v3d.vec3(4, -2, 12), scale: -2 }
	}
	bounds := object.collision_bounds() or { panic('missing scaled collider') }
	assert bounds.min == v3d.vec3(2, -8, 4)
	assert bounds.max == v3d.vec3(8, -4, 12)
}

fn test_sweep_distinguishes_corner_grazes_endpoint_hits_and_thin_boxes() {
	point := v3d.Vec3{}
	mut scene := v3d.Scene{
		objects: [v3d.Object{ collider: v3d.aabb(point, v3d.vec3(1, 1, 1)) }]
	}
	assert scene.sweep(v3d.vec3(-1, 0, 0.5), v3d.vec3(2, 2, 0), point) == none
	start := v3d.vec3(-1, 0.5, 0.5)
	hit := scene.sweep(start, v3d.vec3(1, 0, 0), point) or { panic('expected endpoint contact') }
	assert hit.fraction == 1 && hit.normal == v3d.vec3(-1, 0, 0)
	assert scene.sweep(v3d.vec3(0, 0.5, 0.5), v3d.vec3(-1, 0, 0), point) == none
	inside := scene.sweep(v3d.vec3(0.5, 0.5, 0.5), point, point) or { panic('expected overlap') }
	assert inside.started_inside
	scene.objects[0].collider = v3d.aabb(point, v3d.vec3(4e-16, 1, 1))
	thin := scene.sweep(start, v3d.vec3(2, 0, 0), point) or { panic('expected thin collider hit') }
	assert thin.fraction == 0.5 && thin.normal.x == -1
}

fn test_camera_slides_along_the_remaining_axis_at_two_wall_contacts() {
	x_wall := v3d.Object{
		id:       1
		collider: v3d.aabb(v3d.vec3(2, -10, -10), v3d.vec3(3, 10, 10))
	}
	z_wall := v3d.Object{
		id:       2
		collider: v3d.aabb(v3d.vec3(-10, -10, -7), v3d.vec3(10, 10, -4))
	}
	half := v3d.vec3(0.25, 0.25, 0.25)
	mut results := []v3d.Vec3{}
	for objects in [[x_wall, z_wall], [z_wall, x_wall]] {
		scene := v3d.Scene{ objects: objects }
		mut camera := v3d.Camera{}
		hit := scene.move_camera(mut camera, v3d.vec3(3.5, 2, 7.5), half) or { panic('expected corner contact') }
		assert hit.fraction == 0.5 && hit.object_id == objects[0].id
		assert math.abs(camera.position.y - 2) < 1e-5
		assert camera.position.x > 1.749 && camera.position.x < 1.75
		assert camera.position.z > -3.75 && camera.position.z < -3.749
		results << camera.position
	}
	assert results[0] == results[1]
}

fn test_camera_contact_rounds_away_from_large_coordinate_colliders() {
	scene := v3d.Scene{
		objects: [v3d.Object{
			collider: v3d.aabb(v3d.vec3(1e8, -10, -10), v3d.vec3(1e8 + 128, 10, 10))
		}]
	}
	mut camera := v3d.Camera{}
	half := v3d.vec3(0.25, 0.25, 0.25)
	hit := scene.move_camera(mut camera, v3d.vec3(2e8, 0, 0), half) or { panic('expected high-speed contact') }
	assert hit.normal.x == -1
	assert camera.position.x == math.nextafter32(1e8, 0)
	assert scene.sweep(camera.position, v3d.Vec3{}, half) == none
}

fn test_non_uniform_collision_bounds_follow_the_mesh() {
	mesh := v3d.box(v3d.vec3(2, 2, 2))
	mut obj := v3d.Object{
		mesh: mesh
		collider: mesh.bounds()
		transform: v3d.Transform{ scale: 2, scale_xyz: v3d.vec3(-3, 0.5, 1) }
	}
	assert obj.collision_bounds() == mesh.transformed(obj.transform).bounds()
	scene := v3d.Scene{ objects: [obj] }
	assert scene.sweep(v3d.vec3(5, 0, 5), v3d.vec3(0, 0, -6), v3d.Vec3{}) != none
	obj.transform.scale_xyz = v3d.vec3(1, 0, 1)
	assert obj.collision_bounds() == none
}
