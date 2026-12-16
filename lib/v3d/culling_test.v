module v3d

fn test_cached_bounds_follow_transforms_and_geometry() ! {
	mut f := new_frame(64, 64)!
	f.enable_stats(true)
	mut scene := Scene{ objects: [Object{ id: 7, mesh: box(vec3(1, 1, 1)), transform: Transform{ position: vec3(30, 0, -3) } }] }
	for x in [30, 0, 30, 0] {
		scene.objects[0].transform.position = vec3(x, 0, -3)
		f.render(&scene, Camera{}, RenderOptions{ depth_prepass: true })!
		assert f.render_stats().submitted_triangles == if x == 0 { 24 } else { 0 }
		assert (f.pick(32, 32) != none) == (x == 0)
	}
	tri := face(vec3(-1, -1, 0), vec3(1, -1, 0), vec3(0, 1, 0))
	mut faces := [Transform{ position: vec3(40, 0, 0) }.pose().triangle(tri)]
	scene.objects[0].mesh = Mesh{ triangles: faces }
	f.render(&scene, Camera{}, RenderOptions{})!
	assert f.render_stats().object_draws == 0
	faces[0] = tri
	scene.objects[0].transform.set_scale(vec3(-2, 1, 1))
	f.render(&scene, Camera{}, RenderOptions{})!
	assert f.pick(32, 32)?.object_id == 7
	scene.objects.clear()
	f.render(&scene, Camera{}, RenderOptions{})!
	assert f.bounds.len == 0
}

fn test_culling_keeps_near_plane_and_offscreen_ray_geometry() ! {
	mut f := new_frame(64, 64)!
	f.enable_stats(true)
	flat := face(vec3(-1, -1, -0.2), vec3(1, -1, -0.2), vec3(0, 1, -0.2))
	scene := Scene{
		objects: [
			Object{ id: 1, mesh: Mesh{ triangles: [flat] } },
			Object{ id: 2, mesh: box(vec3(1, 1, 1)), transform: Transform{ position: vec3(100, 0, -3) } },
		]
	}
	for shadows in [false, true] {
		f.render(&scene, Camera{}, RenderOptions{ shadows: shadows })!
		assert f.render_stats().object_draws == 1
		assert f.pick(32, 32)?.object_id == 1
		if shadows {
			assert f.rays.objects[1].triangles.len == 12
		}
	}
}

fn test_winding_after_clipping_and_frustum_opt_out() ! {
	mut f := new_frame(8, 8)!
	front := face(vec3(-2, -1, -2), vec3(2, -1, -2), vec3(0, 1, -0.1))
	back := Triangle{front.b, front.a, front.c}
	f.draw_triangle(back, Material{}, 3)
	assert f.pick(4, 4)?.object_id == 3
	f.set_culling(false, true)
	f.resize(64, 64)!
	f.enable_stats(true)
	f.begin(Camera{}, Color{})!
	f.draw_triangle(back, Material{}, 3)
	assert f.pick(32, 32) == none
	f.draw_triangle(front, Material{}, 4)
	assert f.pick(32, 32)?.object_id == 4
	mut scene := Scene{ objects: [Object{ id: 7, mesh: Mesh{ triangles: [front] }, transform: Transform{ position: vec3(40, 0, 0) } }] }
	options := RenderOptions{ depth_prepass: true }
	f.render(&scene, Camera{}, options)!
	assert f.render_stats().submitted_triangles == 2
	scene.objects[0].transform = Transform{ scale_xyz: vec3(-1, 1, 1) }
	f.render(&scene, Camera{}, options)!
	assert f.pick(32, 32) == none
	f.set_culling(true, false)
	f.render(&scene, Camera{}, options)!
	assert f.pick(32, 32)?.object_id == 7
}
