module v3d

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
