module main

import v3d

fn test_shapes_have_outward_normals_and_no_degenerate_faces() ! {
	meshes := [v3d.sphere(1, 8, 4)!, v3d.capsule(1, 2, 8, 2)!, v3d.cylinder(1, 2, 8)!,
		v3d.cone(1, 2, 8)!, v3d.torus(2, 1, 8, 8)!, v3d.plane(2, 2)!, v3d.grid(2, 3, 3, 4)!]
	counts := [48, 64, 32, 16, 128, 2, 24]
	for k, mesh in meshes {
		assert mesh.triangle_count() == counts[k]
		for i in 0 .. mesh.triangle_count() {
			t := mesh.triangle_at(i)?
			n := (t.b.position - t.a.position).cross(t.c.position - t.a.position)
			assert n.dot(t.a.normal) > 0
			assert n.dot(t.b.normal) > 0
			assert n.dot(t.c.normal) > 0
		}
	}
	assert meshes[1].bounds()?.max.y == 2
	if _ := v3d.grid(1, 1, 1000000, 1000000) { assert false }
	if _ := v3d.cone(0, 1, 8) { assert false }
}
