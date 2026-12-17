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

fn test_triangulate_concave_face_keeps_winding_and_vertex_attributes() ! {
	points := [v3d.vec3(1, 0, 0), v3d.vec3(1, 2, 0), v3d.vec3(1, 2, 2), v3d.vec3(1, 1, 1),
		v3d.vec3(1, 0, 2)]
	mut corners := points.map(v3d.Vertex{ position: it, u: it.y, v: it.z })
	corners[0] = v3d.Vertex{ ...corners[0], normal: v3d.vec3(0, 1, 0) }
	for winding in [1, -1] {
		tris := v3d.triangulate(corners)!
		assert tris.len == 3
		mut area := f32(0)
		for t in tris {
			n := (t.b.position - t.a.position).cross(t.c.position - t.a.position)
			assert n.x * winding > 0
			area += n.x / 2
			for v in [t.a, t.b, t.c] {
				assert v.u == v.position.y && v.v == v.position.z
				expected := if v.position == points[0] {
					v3d.vec3(0, 1, 0)
				} else {
					v3d.vec3(winding, 0, 0)
				}
				assert v.normal == expected
			}
		}
		assert area == 3 * winding
		corners.reverse_in_place()
	}
	assert v3d.triangulate(corners[..2]) == none
	assert v3d.triangulate([corners[0], corners[1], corners[0]]) == none
}
