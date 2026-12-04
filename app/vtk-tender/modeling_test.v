module main

import io.util
import math
import os
import v3d
import vtk

fn mesh_volume(mesh v3d.Mesh) f32 {
	mut volume := f32(0)
	for t in mesh.triangles { volume += t.a.position.dot(t.b.position.cross(t.c.position)) / 6 }
	return volume
}

fn test_solid_boolean_volumes_and_closed_output() {
	a := v3d.box(v3d.vec3(2, 2, 2))
	b := a.transformed(v3d.Transform{ position: v3d.vec3(1, 0, 0) })
	for i, operation in [BooleanOp.union, .difference, .intersection] {
		result := boolean_mesh(a, b, operation) or { panic(err) }
		assert math.abs(mesh_volume(result) - [f32(12), 4, 4][i]) < 0.0001
		solid_polygons(result) or { panic(err) }
	}
	for shape in [polygon_mesh(7, false), polygon_mesh(5, true), sphere_mesh, torus_mesh] {
		assert mesh_volume(shape) > 0
		solid_polygons(shape) or { panic(err) }
	}
	cut := boolean_mesh(a, b.transformed(v3d.Transform{ rotation: v3d.vec3(0, 0.3, 0) }), .difference) or { panic(err) }
	assert mesh_volume(cut) > 0 && mesh_volume(cut) < 8
	solid_polygons(cut) or { panic(err) }
	curved := boolean_mesh(sphere_mesh, a.transformed(v3d.Transform{ position: v3d.vec3(0.94, 0.17, 0.13) }), .intersection) or { panic(err) }
	assert mesh_volume(curved) > 1 && mesh_volume(curved) < mesh_volume(sphere_mesh)
	solid_polygons(curved) or { panic(err) }
	second_cut := boolean_mesh(curved, a.transformed(v3d.Transform{ position: v3d.vec3(0, 0.6, 0), scale: 0.45 }), .difference) or { panic(err) }
	assert mesh_volume(second_cut) < mesh_volume(curved)
	solid_polygons(second_cut) or { panic(err) }
	torus_cut := boolean_mesh(torus_mesh, a.transformed(v3d.Transform{ position: v3d.vec3(0.85, 0.18, 0.1), scale: 0.45 }), .difference) or { panic(err) }
	assert mesh_volume(torus_cut) > 0 && mesh_volume(torus_cut) < mesh_volume(torus_mesh)
	solid_polygons(torus_cut) or { panic(err) }
	empty := boolean_mesh(a, b.transformed(v3d.Transform{ position: v3d.vec3(8, 0, 0) }), .intersection) or { panic(err) }
	assert empty.triangles.len == 0
}

fn test_group_ungroup_and_native_bundle_keep_world_geometry() {
	mut app := vtk.new_app()
	app.rendering = vtk.RenderOptions{ backend: .memory }
	app.init() or { panic(err) }
	defer { app.fini() }
	mut e := &Editor{}
	e.set_project(new_project(true), {
		u32(2): checker_texture
	}, '')
	e.mount(mut app)
	e.toggle_selected(1)
	e.group_selection() or { panic(err) }
	group := e.selected
	assert e.project.entities[group].kind == .group
	e.project.entities[group].transform.scale_xyz = v3d.vec3(1.7, 0.7, 2.3)
	e.project.entities[group].transform.rotation = v3d.vec3(0.1, 0.2, 0.3)
	e.toggle_selected(2)
	e.group_selection() or { panic(err) }
	e.project.entities[e.selected].transform.scale_xyz = v3d.vec3(0.7, 1.4, 1.3)
	e.project.entities[e.selected].transform.rotation = v3d.vec3(0.3, -0.5, 0.7)
	before := e.project.world_mesh(e.project.entities[0]).triangles[0]
	dir := util.temp_dir(pattern: 'vtk-tender-test-*') or { panic(err) }
	defer { os.rmdir_all(dir) or {} }
	path := os.join_path(dir, 'group.vtk3obj')
	selection := e.object_selection()
	save_objects(path, selection.entities) or { panic(err) }
	items, textures := load_objects(path) or { panic(err) }
	assert items.len == 5
	assert textures[u32(2)].sample(0, 0) != textures[u32(2)].sample(0.2, 0)
	e.ungroup_selection() or { panic(err) }
	assert e.project.entities[group].parent == 0
	assert (e.project.world_mesh(e.project.entities[0]).triangles[0].a.position - before.a.position).length() < 0.00001
	e.append_objects(items, textures, 'Import Objects')
	assert e.project.entities.len == 10
	imported := e.project.world_mesh(e.project.entities[5]).triangles[0]
	assert (imported.a.position - before.a.position).length() < 0.00001
}

fn test_wavefront_concave_faces_and_export() {
	document := 'v 0 0 0\nv 2 0 0\nv 2 2 0\nv 1 1 0\nv 0 2 0\nf -5 -4 -3 -2 -1\n'
	mesh := read_obj(document) or { panic(err) }
	assert mesh.triangles.len == 3
	mut area := f32(0)
	for t in mesh.triangles {
		area += (t.b.position - t.a.position).cross(t.c.position - t.a.position).length() / 2
	}
	assert area == 3
	project := Project{
		entities: [Entity{
			id:        1
			name:      'Concave'
			kind:      .mesh
			geometry:  mesh.triangles
			transform: v3d.Transform{ position: v3d.vec3(0, 3, 2), scale_xyz: v3d.vec3(2, 1, 0.5) }
		}]
	}
	dir := util.temp_dir(pattern: 'vtk-tender-test-*') or { panic(err) }
	defer { os.rmdir_all(dir) or {} }
	path := os.join_path(dir, 'shape.obj')
	write_obj(path, &project) or { panic(err) }
	items, _ := load_objects(path) or { panic(err) }
	assert items[0].geometry == project.world_mesh(project.entities[0]).triangles
}

fn test_starter_shadows_and_fog_affect_frame() {
	mut e := &Editor{
		project:  new_project(true)
		textures: {
			u32(2): checker_texture
		}
	}
	e.project.render.grid = false
	e.project.render.light_guides = false
	e.render_view(100, 64) or { panic(err) }
	shadowed := e.frame.rgb().clone()
	e.project.render.shadows = false
	e.frame_dirty = true
	e.render_view(100, 64) or { panic(err) }
	mut darker_ground := 0
	for i in 0 .. e.frame.width * e.frame.height {
		if e.pick_id(i % e.frame.width, i / e.frame.width) == 4 && shadowed[i * 3] < e.frame.rgb()[i * 3] {
			darker_ground++
		}
	}
	assert darker_ground > 5
	clear := e.frame.rgb().clone()
	e.project.entities << Entity{
		id:        5
		name:      'Fog'
		kind:      .fog_point
		rgb:       0xb8cbe5
		transform: v3d.Transform{ position: v3d.vec3(0, 1, 1) }
	}
	e.frame_dirty = true
	e.render_view(100, 64) or { panic(err) }
	assert e.frame.rgb() != clear
	e.project.render.fog = false
	e.frame_dirty = true
	e.render_view(100, 64) or { panic(err) }
	assert e.frame.rgb() == clear
}
