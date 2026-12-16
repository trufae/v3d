module main

import v3d

fn test_indexed_mesh_has_stable_indices_and_bounds() ! {
	t := v3d.face(v3d.vec3(-1, -1, -2), v3d.vec3(1, -1, -2), v3d.vec3(0, 1, -2))
	mut vertices := [t.a, t.b, t.c, v3d.Vertex{position: v3d.vec3(100, 0, 0)}]
	mut indices := [u32(0), 1, 2]
	mesh := v3d.indexed_mesh(vertices, indices)!
	vertices[0] = vertices[1]
	indices[0] = 2
	assert mesh.triangle_count() == 1
	assert mesh.triangle_at(0)? == t
	assert mesh.triangle_at(1) == none
	assert mesh.bounds()?.max.x == 1
	assert mesh.transformed(v3d.Transform{ scale: 2 }).bounds()?.max.x == 2
	if _ := v3d.indexed_mesh(vertices, [u32(0), 1, 4]) { assert false }
	if _ := v3d.indexed_mesh(vertices, [u32(1)]) { assert false }
	mut frame := v3d.new_frame(17, 17)!
	scene := v3d.Scene{ objects: [v3d.Object{ mesh: mesh, id: 1 }] }
	frame.render_with_options(&scene, v3d.Camera{}, v3d.RenderOptions{track_triangles: true, shadows: true})!
	assert frame.triangle_at(8, 8)? == 0
}
