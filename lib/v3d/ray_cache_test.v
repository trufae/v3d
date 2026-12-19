module v3d

fn test_parallel_rays_include_box_faces_edges_and_zero_thickness_slabs() {
	bounds := aabb(vec3(-1, -2, -5), vec3(1, 2, -3))
	for zero in [f32(0), f32(-0.0)] {
		direction := vec3(zero, zero, -1)
		for x in [f32(-1), 0, 1] {
			for y in [f32(-2), 0, 2] {
				segment := Ray{vec3(x, y, 0), direction}.segment()
				assert segment.crosses(bounds, 3)
				assert !segment.crosses(bounds, 2.99)
				assert segment.crosses(aabb(vec3(x, y, -5), vec3(x, y, -3)), 4)
			}
		}
		for origin in [vec3(-1.001, 0, 0), vec3(1.001, 0, 0), vec3(0, -2.001, 0), vec3(0, 2.001, 0)] {
			assert !Ray{origin, direction}.segment().crosses(bounds, 10)
		}
	}
	// A parallel boundary on the last axis must preserve the earlier interval.
	assert !Ray{vec3(-3, 0, -3), vec3(1, 0, 0)}.segment().crosses(bounds, 1)
	assert Ray{vec3(3, 0, -3), vec3(-1, 0, 0)}.segment().crosses(bounds, 2)
}

fn test_ray_cache_updates_only_changed_geometry() ! {
	mut scene := Scene{
		objects: [Object{mesh: box(vec3(2, 2, 2))}, Object{mesh: sphere(1, 8, 4)!}]
		lights: [Light{}]
	}
	mut frame := new_frame(8, 8)!
	opts := RenderOptions{shadows: true}
	frame.render_with_options(&scene, Camera{}, opts)!
	first := frame.rays.objects[0].triangles.data
	second := frame.rays.objects[1].triangles.data
	assert frame.rays.shadows.items.len == 60
	scene.objects[0].material = Material{no_shadow: true}
	scene.objects[1].transform.position = vec3(10, 0, 0)
	frame.render_with_options(&scene, Camera{}, opts)!
	assert first == frame.rays.objects[0].triangles.data
	assert second != frame.rays.objects[1].triangles.data
	assert frame.rays.shadows.items.len == 48
	assert frame.rays.objects[1].bounds.min.x == 9
	scene.objects[0].mesh = box(vec3(4, 4, 4))
	scene.lights = [Light{kind: .point, position: vec3(50, 0, 0), range: 1}]
	frame.render_with_options(&scene, Camera{}, opts)!
	assert frame.rays.objects[0].bounds.max.x == 2
	assert frame.rays.shadows.items.len == 0
	scene.objects.clear()
	frame.render_with_options(&scene, Camera{}, opts)!
	assert frame.rays.objects.len == 0
}

fn test_shared_directional_tree_matches_all_blockers() ! {
	objects := [
		Object{mesh: sphere(1, 10, 6)!},
		Object{mesh: box(vec3(2, 2, 2)), transform: Transform{position: vec3(2, 0, 0)}},
	]
	scene := Scene{objects: objects}
	lights := [Light{}, Light{direction: vec3(1, 0, 0)}, Light{intensity: 0}]
	mut rays := RayScene{}
	rays.update(&scene, RenderOptions{shadows: true}, lights)
	assert rays.shadows.items.len == 112
	assert rays.shadow_roots[0] == rays.shadow_roots[1]
	for x in -12 .. 34 {
		for y in -12 .. 12 {
			ray := Ray{vec3(f32(x) / 10, f32(y) / 10, 3), vec3(0, 0, -1)}
			mut blocked := false
			for obj in rays.objects {
				for t in obj.triangles {
					if _, _ := ray.intersect(t, 10) { blocked = true }
				}
			}
			assert rays.occluded(1, ray, 10) == blocked
			assert !rays.occluded(0, ray, 1)
			assert !rays.occluded(2, ray, 10)
		}
	}
	assert same_light_ranges([lights[0]], [lights[1]])
	assert !same_light_ranges([lights[0]], [lights[2]])
}

fn test_reflection_tree_matches_linear_scan_and_tracks_changes() ! {
	mesh := sphere(1, 12, 8)!
	reflector := Material{reflection: Reflection{mode: .scene, strength: 1}}
	mut scene := Scene{
		objects: [
			Object{id: 3, mesh: mesh, material: reflector},
			Object{id: 1, mesh: mesh},
			Object{id: 5, mesh: box(vec3(1, 1, 1)), transform: Transform{position: vec3(1, 0, 0)}},
		]
		shadow_objects: [Object{mesh: box(vec3(4, 4, 4))}]
	}
	mut rays := RayScene{}
	options := RenderOptions{shadows: true}
	rays.update(&scene, options, [])
	assert rays.reflections.items.len == 348
	for x in -18 .. 19 {
		for y in -12 .. 13 {
			ray := Ray{vec3(f32(x) / 10, f32(y) / 10, 4), vec3(0, 0, -1)}
			if expected := rays.trace_linear(ray, 12) {
				hit := rays.trace(ray, 12) or { return error('tree missed a visible triangle') }
				assert hit == expected
			} else {
				assert rays.trace(ray, 12) == none
			}
		}
	}
	center := Ray{vec3(0, 0, 4), vec3(0, 0, -1)}
	first := rays.trace(center, 12)?
	assert first.object == 0
	assert rays.trace(center, first.distance) == none
	mask := texture_alpha(1, 1, [u8(1), 2, 3], [u8(0)])!
	scene.objects[0].material = Material{...reflector, alpha_test: 0.5, texture: mask}
	rays.update(&scene, options, [])
	assert rays.trace(center, 12)?.object == 1
	scene.objects[1].transform.position = vec3(5, 0, 0)
	rays.update(&scene, options, [])
	assert rays.trace(center, 12) == none
}

fn test_point_light_tree_matches_triangle_tests_for_flat_and_repeated_faces() {
	mut triangles := []Triangle{}
	for i in -8 .. 9 {
		x := f32(i)
		triangles << face(vec3(x, -1, -3), vec3(x + 1, -1, -3), vec3(x, 1, -3))
	}
	// Coincident bounds cannot be separated by any centroid split.
	for _ in 0 .. 10 {
		triangles << face(vec3(-8, -1, -6), vec3(8, -1, -6), vec3(0, 1, -6))
	}
	scene := Scene{objects: [Object{mesh: Mesh{triangles: triangles}}]}
	light := Light{kind: .point, position: vec3(0, 0, 1), range: 20}
	mut rays := RayScene{}
	rays.update(&scene, RenderOptions{shadows: true}, [light])
	for x in -18 .. 19 {
		for y in -6 .. 7 {
			origin := vec3(f32(x) / 2, f32(y) / 3, -8)
			offset := light.position - origin
			ray := Ray{origin, offset.normalized()}
			limit := offset.length()
			mut blocked := false
			for t in triangles {
				if _, _ := ray.intersect(t, limit) { blocked = true }
			}
			assert rays.occluded(0, ray, limit) == blocked
		}
	}
}
