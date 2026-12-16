module main

import v3d

fn test_nearest_rank_percentiles() {
	assert percentile([u64(4)], 95) == 4
	values := []u64{len: 20, init: u64(index + 1)}
	assert percentile(values, 50) == 10
	assert percentile(values, 95) == 19
}

fn test_workloads_have_fixed_geometry() ! {
	for name in workloads {
		scene := benchmark_scene(name)!
		assert scene.objects.len == if name == 'offscreen' { 121 } else { 41 }
		assert scene.objects[1].mesh.triangle_count() == 168
		assert scene.objects[1].transform.position.x < -4.5
		assert scene.objects[40].transform.position.x > 4.5
		assert (scene.objects[0].material.reflection.strength > 0) == (name == 'reflections')
		assert (scene.objects[1].material.opacity < 1) == (name == 'blend')
	}
}

fn test_workers_match_serial_pixels_picking_and_counters() ! {
	camera := v3d.look_at_checked(v3d.vec3(4, 4, 7), v3d.vec3(0, 0.5, 0), v3d.Lens{})!
	mut serial := v3d.new_frame(99, 67)!
	mut tiled := v3d.new_frame(1, 1)!
	tiled.set_workers(4)!
	tiled.resize(99, 67)!
	serial.enable_stats(true)
	tiled.enable_stats(true)
	for name in workloads {
		scene := benchmark_scene(name)!
		options := v3d.RenderOptions{ shadows: name == 'shadows', depth_prepass: name == 'prepass', track_triangles: true }
		serial.render(&scene, camera, options)!
		tiled.render(&scene, camera, options)!
		assert serial.rgb() == tiled.rgb()
		a, b := serial.render_stats(), tiled.render_stats()
		assert a.shaded_pixels == b.shaded_pixels
		assert a.rasterized_triangles == b.rasterized_triangles
		assert a.submitted_triangles == b.submitted_triangles
		for y in 0 .. serial.height {
			for x in 0 .. serial.width {
				left := serial.pick(x, y) or { v3d.PixelHit{} }
				right := tiled.pick(x, y) or { v3d.PixelHit{} }
				assert left == right
				assert (serial.triangle_at(x, y) or { -1 }) == (tiled.triangle_at(x, y) or { -1 })
			}
		}
	}
}
