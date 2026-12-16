module main

import v3d

fn test_mesh_editing() ! {
	a := v3d.plane(2, 2)!
	b := v3d.box(v3d.vec3(2, 2, 2))
	m := v3d.merge_meshes([a, b])
	assert m.triangle_count() == 14
	assert m.reversed_winding().reversed_winding().triangle_at(0)? == a.triangle_at(0)?
	assert b.with_normals(false).triangle_at(0)? == b.triangle_at(0)?
	assert b.with_normals(true).triangle_at(0)?.a.normal.x > 0
	assert b.triangle_at(0)?.a.normal.x == 0
}
