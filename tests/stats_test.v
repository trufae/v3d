module main

import v3d

fn test_frame_statistics() ! {
	mut f := v3d.new_frame(32, 32)!
	f.enable_stats(true)
	f.resize(64, 64)!
	f.begin(v3d.Camera{}, v3d.Color{})!
	for z in [f32(-2), f32(2)] {
		f.draw_triangle(v3d.face(v3d.vec3(-4, -1, z), v3d.vec3(4, -1, z), v3d.vec3(0, 1, z)),
			v3d.Material{}, 1)
	}
	f.finish_linear(v3d.Grade{})
	stats := f.render_stats()
	assert stats.draw_calls == 2 && stats.submitted_triangles == 2
	assert stats.rejected_triangles == 1 && stats.clipped_triangles == 1
	assert stats.rasterized_triangles > 1 && stats.shaded_pixels > 0
	assert stats.frame_ns >= stats.finish_ns
	f.begin(v3d.Camera{}, v3d.Color{})!
	assert f.render_stats() == v3d.RenderStats{}
	assert stats.submitted_triangles == 2
}

fn test_prepass_statistics_do_not_change_pixels() ! {
	mut f := v3d.new_frame(32, 32)!
	scene := v3d.Scene{objects: [v3d.Object{mesh: v3d.box(v3d.vec3(1, 1, 1))}]}
	camera := v3d.look_at(v3d.vec3(0, 0, 3), v3d.Vec3{}, v3d.Lens{})
	options := v3d.RenderOptions{depth_prepass: true}
	f.render(&scene, camera, options)!
	expected := f.rgb().clone()
	assert f.render_stats() == v3d.RenderStats{}
	f.enable_stats(true)
	f.render(&scene, camera, options)!
	stats := f.render_stats()
	assert stats.submitted_triangles == 24 && stats.object_draws == 2 && stats.draw_calls == 1
	assert stats.shaded_pixels > 0 && stats.frame_ns > 0
	assert f.rgb() == expected
}
