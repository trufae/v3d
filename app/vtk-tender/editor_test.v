module main

import encoding.base64
import encoding.csv
import io.util
import math
import os
import v3d
import vtk

fn test_workspace_renders_and_edits_via_vtk_events() {
	mut app := vtk.new_app()
	app.rendering = vtk.RenderOptions{ backend: .memory }
	app.init() or { panic(err) }
	defer { app.fini() }
	app.dispatch(vtk.Event{ kind: .resize, width: 100, height: 30 })
	mut editor := &Editor{}
	editor.set_project(new_project(true), {
		u32(2): checker_texture
	}, '')
	editor.mount(mut app)
	app.redraw()
	assert app.snapshot().contains('OUTLINER')
	assert app.snapshot().contains('Point Light')
	assert app.snapshot().contains('▀')
	view := editor_layout(editor.canvas.content_rect()).viewport
	assert editor.frame.width == view.w
	assert editor.frame.height == view.h * 2

	x, y := find_object_cell(editor, view, 2)
	assert x >= view.x
	assert y >= view.y
	app.dispatch(vtk.Event{ key: `e` })
	before := editor.project.entities[1].transform.rotation
	app.dispatch(vtk.Event{ kind: .mouse, x: x, y: y, button: .left, pressed: true })
	assert editor.selected == 1
	assert editor.canvas.has_mouse_capture()
	app.dispatch(vtk.Event{ kind: .mouse, x: x + 3, y: y + 1, button: .left, pressed: true, motion: true })
	app.dispatch(vtk.Event{ kind: .mouse, x: x + 4, y: y + 1, button: .left, pressed: true, motion: true })
	app.dispatch(vtk.Event{ kind: .mouse, x: x + 4, y: y + 1, button: .left })
	after := editor.project.entities[1].transform.rotation
	assert after.y != before.y
	assert editor.modified()
	assert !editor.canvas.has_mouse_capture()
	assert editor.history.undo.len == 1
	app.dispatch(vtk.Event{ key: `z`, ctrl: true })
	assert editor.project.entities[1].transform.rotation == before
	assert !editor.modified()
	app.dispatch(vtk.Event{ key: `y`, ctrl: true })
	assert editor.project.entities[1].transform.rotation == after

	app.redraw()
	inspector := editor_layout(editor.canvas.content_rect()).inspector
	click_cell(mut app, inspector.x + left_tab_width + 3, inspector.y)
	assert editor.render_tab
	click_cell(mut app, inspector.x + 3, inspector.y + 1)
	app.redraw()
	assert editor.project.render.unlit
	assert app.snapshot().contains('Perspective / Unlit')
	assert app.snapshot().contains('Light/fog guides')

	app.dispatch(vtk.Event{ kind: .resize, width: 44, height: 16 })
	app.redraw()
	assert editor_layout(editor.canvas.content_rect()).inspector.w == 0
	assert editor.frame.width == editor.canvas.content_rect().w
	app.dispatch(vtk.Event{ key: `3` })
	assert editor.project.entities.len == 5
	assert editor.project.entities[editor.selected].kind == .light
}

fn find_object_cell(editor &Editor, view vtk.Rect, id u32) (int, int) {
	for y in 1 .. view.h {
		for x in 0 .. view.w {
			if editor.pick_id(x, y * 2) == id && editor.pick_id(x, y * 2 + 1) == id {
				return view.x + x, view.y + y
			}
		}
	}
	return -1, -1
}

fn click_cell(mut app vtk.App, x int, y int) {
	app.dispatch(vtk.Event{ kind: .mouse, x: x, y: y, button: .left, pressed: true })
	app.dispatch(vtk.Event{ kind: .mouse, x: x, y: y, button: .left })
}

fn test_project_round_trip_keeps_images_and_render_settings() {
	dir := util.temp_dir(pattern: 'vtk-tender-test-*') or { panic(err) }
	defer { os.rmdir_all(dir) or {} }
	path := os.join_path(dir, 'model.vtk3d')
	image := 'P6\n1 1\n255\n'.bytes()
	mut bytes := image.clone()
	bytes << [u8(255), 0, 0]
	mut project := new_project(true)
	project.entities[0].texture_kind = .image
	project.entities[0].image_name = 'Warm red.ppm'
	project.entities[0].image_data = base64.encode(bytes)
	project.render.unlit = true
	project.render.exposure = 1.5
	project.render.linear = false
	project.render.display = .ascii_background
	project.render.color_depth = .ansi256
	project.orbit.distance = 6.25
	save_project(path, &project) or { panic(err) }
	loaded, textures := load_project(path) or { panic(err) }
	assert loaded.entities.len == 4
	assert loaded.entities[0].texture_kind == .image
	assert loaded.entities[0].image_name == 'Warm red.ppm'
	assert loaded.entities[0].transform.position == project.entities[0].transform.position
	assert loaded.entities[2].kind == .light
	assert loaded.render.unlit && !loaded.render.linear
	assert loaded.render.exposure == 1.5
	assert loaded.render.display == .ascii_background
	assert loaded.render.color_depth == .ansi256
	assert loaded.orbit.distance == 6.25
	assert textures[u32(1)].sample(0, 0) == v3d.color(1, 0, 0)
	assert textures[u32(2)].sample(0.01, 0.01) != textures[u32(2)].sample(0.13, 0.01)

	os.write_file(path, '{"version":999}') or { panic(err) }
	load_project(path) or {
		assert err.msg().contains('version')
		return
	}
	assert false, 'A version the editor does not support was accepted'
}

fn test_csv_exports_world_space_triangle_corners() {
	dir := util.temp_dir(pattern: 'vtk-tender-test-*') or { panic(err) }
	defer { os.rmdir_all(dir) or {} }
	path := os.join_path(dir, 'geometry.csv')
	mut project := new_project(true)
	project.entities[0].name = 'Cube, "large"'
	project.entities[0].transform = v3d.Transform{
		position: v3d.vec3(3, 4, 5)
		rotation: v3d.vec3(0, f32(math.pi / 2), 0)
		scale:    2
	}
	export_csv(path, &project) or { panic(err) }
	mut reader := csv.new_reader_from_file(path, csv.ReaderConfig{}) or { panic(err) }
	header := reader.read() or { panic(err) }
	assert header[5..13] == ['x', 'y', 'z', 'nx', 'ny', 'nz', 'u', 'v']
	first := reader.read() or { panic(err) }
	assert first[..5] == ['1', 'Cube, "large"', 'cube', '0', '0']
	for i, expected in [1.0, 2.0, 3.0, -1.0, 0.0, 0.0, 0.0, 0.0] {
		assert math.abs(first[5 + i].f64() - expected) < 0.00001
	}
	mut count := 1
	for {
		row := reader.read() or { break }
		assert row.len == header.len
		assert row[2] in ['cube', 'sphere', 'plane']
		count++
	}
	assert count == 3 * (12 + 32 * 15 * 2 + 2)
}

fn test_component_drag_and_extrusion() {
	mut app := vtk.new_app()
	app.rendering = vtk.RenderOptions{ backend: .memory }
	app.init() or { panic(err) }
	defer { app.fini() }
	app.dispatch(vtk.Event{ kind: .resize, width: 100, height: 34 })
	mut e := &Editor{}
	e.set_project(new_project(true), {
		u32(2): checker_texture
	}, '')
	e.mount(mut app)
	app.dispatch(vtk.Event{ key: `6` })
	app.dispatch(vtk.Event{ key: `w` })
	app.redraw()
	view := editor_layout(e.canvas.content_rect()).viewport
	x, y := find_object_cell(e, view, 1)
	assert x >= view.x && y >= view.y
	app.dispatch(vtk.Event{ kind: .mouse, x: x, y: y, button: .left, pressed: true })
	assert e.component_mode == .edge
	assert e.component.triangle >= 0
	before := e.picked_triangle() or { panic('no triangle under selected edge') }
	app.dispatch(vtk.Event{ kind: .mouse, x: x + 1, y: y, button: .left, pressed: true, motion: true })
	app.dispatch(vtk.Event{ kind: .mouse, x: x + 1, y: y, button: .left })
	after := e.picked_triangle() or { panic('selected edge was lost') }
	assert before != after
	assert e.project.entities[0].geometry.len == 12
	app.dispatch(vtk.Event{ key: `7` })
	app.dispatch(vtk.Event{ key: `q` })
	app.redraw()
	vx, vy := find_object_cell(e, view, 1)
	click_cell(mut app, vx, vy)
	assert e.component_mode == .vertex
	assert e.component.triangle >= 0
	app.dispatch(vtk.Event{ key: `5` })
	click_cell(mut app, vx, vy)
	assert e.component_mode == .triangle
	e.extrude_triangle(0.25) or { panic(err) }
	assert e.project.entities[0].geometry.len == 18
	assert e.modified()
	app.dispatch(vtk.Event{ key: `z`, ctrl: true })
	assert e.project.entities[0].geometry.len == 12
	app.dispatch(vtk.Event{ key: `z`, ctrl: true })
	assert e.project.entities[0].geometry.len == 0
	app.dispatch(vtk.Event{ key: `z`, ctrl: true, shift: true })
	assert e.project.entities[0].geometry.len == 12
}

fn test_display_modes_and_v1_projects() {
	mut app := vtk.new_app()
	app.rendering = vtk.RenderOptions{ backend: .memory }
	app.init() or { panic(err) }
	defer { app.fini() }
	mut e := &Editor{}
	e.set_project(new_project(true), {
		u32(2): checker_texture
	}, '')
	e.mount(mut app)
	e.project.render.display = .braille_mono
	app.redraw()
	view := editor_layout(e.canvas.content_rect()).viewport
	assert e.frame.width == view.w * 2
	assert e.frame.height == view.h * 4
	assert app.snapshot().runes().any(it >= 0x2800 && it <= 0x28ff)
	e.project.render.display = .ascii_mono
	app.invalidate()
	app.redraw()
	assert e.frame.width == view.w
	assert !app.snapshot().runes().any(it >= 0x2800 && it <= 0x28ff)

	dir := util.temp_dir(pattern: 'vtk-tender-v1-*') or { panic(err) }
	defer { os.rmdir_all(dir) or {} }
	path := os.join_path(dir, 'legacy.vtk3d')
	os.write_file(path, '{"version":1,"entities":[{"id":1,"name":"Legacy","kind":"cube","transform":{"scale":2}}]}') or { panic(err) }
	project, _ := load_project(path) or { panic(err) }
	assert project.version == scene_version
	assert project.entities[0].transform.scale_xyz.scale(project.entities[0].transform.scale) == v3d.vec3(2, 2, 2)
	assert project.render.shadows
	assert project.render.color_depth == .truecolor
}

fn test_viewport_emits_indexed_colors_for_blocks_and_ascii_background() {
	mut screen := vtk.Screen{}
	screen.resize(16, 5)
	mut editor := Editor{ project: new_project(true) }
	view := vtk.Rect{0, 0, 16, 5}
	for mode in [DisplayMode.blocks, .mono_blocks, .ascii_background] {
		editor.project.render.display = mode
		editor.project.render.color_depth = .truecolor
		editor.paint_view(mut screen, view)
		assert screen.diff().contains('48;2;')
		editor.project.render.color_depth = .ansi256
		editor.paint_view(mut screen, view)
		assert screen.diff().contains('48;5;')
	}
	screen.ascii = true
	editor.project.render.display = .braille_foreground
	editor.paint_view(mut screen, view)
	assert screen.snapshot().runes().all(it < 128)
	assert screen.diff().contains('38;5;')
}
