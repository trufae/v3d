module v3d

fn test_sparse_tile_batches_only_schedule_occupied_tiles_once() ! {
	mut f := new_frame(256, 256)!
	f.set_workers(8)!
	f.start_tiles(1)
	context := RenderContext{}
	surface := new_surface(Material{}, 7)
	f.tiles.surfaces[0] = surface
	for x in [f32(-0.15), 0.15, -0.15] {
		t := face(vec3(x - 0.05, 0.1, -2), vec3(x + 0.05, 0.1, -2), vec3(x, 0.2, -2))
		f.draw_surface(t, &surface, &context)
		f.draw_surface(t, &surface, &context)
		assert f.tiles.active.len == 1
		assert f.tiles.refs.len == 2
		f.flush_tiles(&context)
		assert f.tiles.active.len == 0
		assert f.tiles.first.all(it == -1)
	}
	assert f.pick(111, 112)?.object_id == 7
	assert f.pick(144, 112)?.object_id == 7
}

fn test_tile_batch_limits_and_equal_depth_order() ! {
	triangle := face(vec3(-0.02, -0.02, -2), vec3(0.02, -0.02, -2), vec3(0, 0.02, -2))
	mesh := Mesh{ triangles: []Triangle{len: max_tile_jobs + 1, init: triangle} }
	scene := Scene{ objects: [Object{ id: 19, mesh: mesh }] }
	mut f := new_frame(65, 65)!
	f.set_workers(3)!
	f.enable_stats(true)
	f.render(&scene, Camera{}, RenderOptions{ track_triangles: true })!
	assert f.tiles.jobs.cap >= max_tile_jobs
	assert f.tiles.jobs.len == 0 && f.tiles.refs.len == 0
	assert f.render_stats().submitted_triangles == max_tile_jobs + 1
	assert f.pick(32, 32)?.object_id == 19
	assert f.triangle_at(32, 32)? == 0
}

fn test_callbacks_bypass_tiles_and_workers_survive_resize() ! {
	shader := fn (fragment Fragment, base Color) Color { return base }
	mesh := box(vec3(1, 1, 1))
	mut scene := Scene{ objects: [Object{ mesh: mesh, material: Material{ shader: shader } }] }
	mut f := new_frame(1, 1)!
	f.set_workers(3)!
	f.resize(65, 65)!
	camera := look_at(vec3(0, 0, 3), Vec3{}, Lens{})
	f.render(&scene, camera, RenderOptions{})!
	assert f.workers == 3 && f.tiles.first.len == 0
	expected := f.rgb().clone()
	scene.objects[0].material = Material{}
	f.render(&scene, camera, RenderOptions{})!
	assert f.tiles.first.len == 9
	assert f.rgb() == expected
	f.set_workers(1)!
	f.render(&scene, camera, RenderOptions{})!
	assert f.rgb() == expected
}

fn test_only_scenes_with_all_shaders_thread_safe_use_tiles() ! {
	shader := fn (fragment Fragment, base Color) Color {
		return base.scale(1 / fragment.depth)
	}
	mesh := box(vec3(1, 1, 1))
	safe := Material{ shader: shader, shader_thread_safe: true }
	mut scene := Scene{ objects: [
		Object{ id: 7, mesh: mesh, material: safe },
		Object{ id: 8, mesh: mesh, material: Material{ shader: shader } },
	] }
	mut f := new_frame(97, 81)!
	f.enable_stats(true)
	camera := look_at(vec3(0, 0, 2), Vec3{}, Lens{})
	options := RenderOptions{ depth_prepass: true }
	f.set_workers(4)!
	f.render(&scene, camera, options)!
	assert f.tiles.first.len == 0
	expected := f.rgb().clone()
	stats := f.render_stats()
	scene.objects[1].material = safe
	f.render(&scene, camera, options)!
	assert f.tiles.first.len > 0
	assert f.rgb() == expected
	assert f.pick(48, 40)?.object_id == 7
	assert f.render_stats().shaded_pixels == stats.shaded_pixels
}
