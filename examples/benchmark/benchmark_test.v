module main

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
