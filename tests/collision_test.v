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
