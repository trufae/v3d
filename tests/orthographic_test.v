module main

import v3d

fn test_ortho() ! {
	c := v3d.Camera{ lens: v3d.Lens{ ortho_height: 4, shift_y: 0.25 } }
	mut f := v3d.new_frame(128, 64)!
	f.begin(c, v3d.Color{})!
	for z in [-2, -10] {
		p := v3d.vec3(1, 1, z)
		q := f.project(p)?
		assert q.x == 80 && q.y == 32
		assert f.unproject(q)? == p
	}
	r := c.ray(128, 64, 80, 32)!
	assert r.origin == v3d.vec3(1, 1, 0) && r.direction == v3d.vec3(0, 0, -1)
	fr := c.frustum(128, 64)!
	assert !fr.intersects(v3d.Aabb{v3d.vec3(5, 0, -50), v3d.vec3(6, 1, -10)})
	t := v3d.face(v3d.vec3(-2, -2, -2), v3d.vec3(2, -2, -6), v3d.vec3(0, 2, -4))
	s := v3d.Scene{ objects: [v3d.Object{ id: 1, mesh: v3d.Mesh{ triangles: [t] } }] }
	for workers in [1, 3] {
		f.set_workers(workers)!
		f.render(&s, c, v3d.RenderOptions{ depth_prepass: true })!
		assert f.pick(64, 48)?.depth == 4.03125
	}
}
