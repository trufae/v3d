module main

fn test_scene_timestamps_are_seekable() {
	mut p := movie(160, 90)!
	// Exercise all cuts and every lazy cache in non-chronological order.
	indices := [899, 605, 514, 12, 120, 255, 424, 577, 651, 782, 150, 300, 450, 600, 750]
	mut frames_by_time := map[int][]u8{}
	for index in indices {
		p.render(index)
		pixels := p.frame.rgb()
		assert pixels.len == 160 * 90 * 3
		assert pixels.any(it > 90)
		frames_by_time[index] = pixels.clone()
	}
	assert p.particles.len == particle_count
	for index in indices.reverse() {
		p.render(index)
		assert p.frame.rgb() == frames_by_time[index], 'frame ${index} changed on replay'
	}
}

fn test_hero_key_and_graph_timings() {
	keys := keyboard()
	assert keys.filter(it.name == 'Enter')[0].time == f32(2.55)
	assert keys.filter(it.name == 'R')[0].time == f32(0.62)
	assert keys.filter(it.name == '2')[0].time == f32(0.82)
	g := graph()!
	assert g.nodes.len == 6
	assert g.edges.len == 6
	assert g.edges[0].path.sample(1).x == g.nodes[1].pos.x
}
