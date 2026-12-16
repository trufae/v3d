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
	assert frame.rays.blockers.len == 60
	scene.objects[0].material = Material{no_shadow: true}
	scene.objects[1].transform.position = vec3(10, 0, 0)
	frame.render_with_options(&scene, Camera{}, opts)!
	assert first == frame.rays.objects[0].triangles.data
	assert second != frame.rays.objects[1].triangles.data
	assert frame.rays.blockers.len == 48
	assert frame.rays.objects[1].bounds.min.x == 9
	scene.objects[0].mesh = box(vec3(4, 4, 4))
	scene.lights = [Light{kind: .point, position: vec3(50, 0, 0), range: 1}]
	frame.render_with_options(&scene, Camera{}, opts)!
	assert frame.rays.objects[0].bounds.max.x == 2
	assert frame.rays.blockers.len == 0
	scene.objects.clear()
	frame.render_with_options(&scene, Camera{}, opts)!
	assert frame.rays.objects.len == 0
}
