module main

fn test_logo_spins_and_loops() {
	mut p := movie(320, 180)!
	p.render(0)
	first := p.frame.rgb().clone()
	assert p.frame.pick(100, 90)?.object_id == 1
	assert p.frame.pick(253, 60)?.object_id == 2
	p.render(frames / 3)
	assert p.frame.rgb() != first
	p.render(frames / 2)
	assert p.frame.pick(220, 90)?.object_id == 1
	p.render(frames)
	assert p.frame.rgb() == first
}
