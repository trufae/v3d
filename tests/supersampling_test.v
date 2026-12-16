module main

import v3d

fn test_supersampling() ! {
	t := v3d.face(v3d.vec3(-1, -1, -2), v3d.vec3(1, -1, -2), v3d.vec3(-1, 1, -2))
	s := v3d.Scene{ objects: [v3d.Object{ id: 4, mesh: v3d.Mesh{ triangles: [t] }, material: v3d.Material{ unlit: true } }] }
	mut f := v3d.new_frame(33, 33)!
	c := v3d.Camera{ lens: v3d.Lens{ ortho_height: 2 } }
	o := v3d.RenderOptions{ track_triangles: true }
	f.set_supersampling(2)!
	f.set_workers(3)!
	f.render(&s, c, o)!
	f.finish_linear(v3d.Grade{})
	assert f.rgb().any(it > 0 && it < 255)
	assert f.pick(16, 16)?.object_id == 4
	assert f.triangle_at(16, 16)? == 0
	f.set_supersampling(1)!
	f.render(&s, c, o)!
	f.finish_linear(v3d.Grade{})
	assert !f.rgb().any(it > 0 && it < 255)
	f.resize(2049, 2)!
	f.set_supersampling(2)!
	f.render(&s, c, o) or { return }
	assert false
}
