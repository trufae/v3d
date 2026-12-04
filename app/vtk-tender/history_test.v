module main

import io.util
import os
import v3d
import vtk

fn test_history_jumps_saved_state_and_new_branch() {
	mut app := vtk.new_app()
	app.rendering = vtk.RenderOptions{ backend: .memory }
	app.init() or { panic(err) }
	defer { app.fini() }
	dir := util.temp_dir(pattern: 'vtk-tender-history-*') or { panic(err) }
	defer { os.rmdir_all(dir) or {} }
	mut e := &Editor{}
	e.set_project(new_project(false), map[u32]v3d.Texture{}, os.join_path(dir, 'history.vtk3d'))
	e.mount(mut app)
	app.redraw()
	assert app.snapshot().contains('Edit')
	app.dispatch(vtk.Event{ key: `1` })
	assert e.modified()
	assert e.save(mut app, false)
	assert !e.modified()
	app.dispatch(vtk.Event{ key: `2` })
	app.dispatch(vtk.Event{ key: `3` })
	assert e.project.entities.len == 3
	// Select the second History row to undo both edits since the save.
	app.after(0, fn (mut app vtk.App) {
		app.dispatch(vtk.Event{ key: int(vtk.Key.down) })
		app.dispatch(vtk.Event{ key: int(vtk.Key.enter) })
	})
	e.run_action(.history, mut app)
	assert e.project.entities.len == 1
	assert e.project.entities[0].kind == .cube
	assert !e.modified()
	assert !e.window.text().ends_with('*')
	app.dispatch(vtk.Event{ key: `z`, ctrl: true })
	assert e.project.entities.len == 0
	assert e.modified()
	app.dispatch(vtk.Event{ key: `z`, ctrl: true, shift: true })
	assert e.project.entities.len == 1
	assert !e.modified()
	app.dispatch(vtk.Event{ key: `z`, ctrl: true })
	app.dispatch(vtk.Event{ key: `2` })
	assert e.project.entities[0].kind == .sphere
	assert e.modified()
	assert e.history.redo.len == 0
	app.dispatch(vtk.Event{ key: `y`, ctrl: true })
	assert e.project.entities.len == 1
}

fn test_object_clipboard_remaps_group_ids_and_keeps_textures() {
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
	app.dispatch(vtk.Event{ key: `g`, ctrl: true })
	assert e.project.entities.len == 5
	assert e.selected == 4
	app.dispatch(vtk.Event{ key: `c`, ctrl: true })
	assert app.is_running()
	assert e.history.undo.len == 1
	clip := app.clipboard_data[ObjectClipboard]() or { panic('copy did not populate the VTK clipboard') }
	assert clip.items.len == 3
	app.dispatch(vtk.Event{ key: `v`, ctrl: true })
	assert e.project.entities.len == 8
	group := e.project.entities[e.selected]
	assert group.kind == .group
	assert group.id != 5
	sphere := e.project.entities.filter(it.kind == .sphere && it.parent == group.id)[0]
	assert sphere.id != 2
	assert e.textures[sphere.id].sample(0, 0) != e.textures[sphere.id].sample(0.13, 0)
	app.dispatch(vtk.Event{ key: `x`, ctrl: true })
	assert e.project.entities.len == 5
	assert sphere.id !in e.textures
	app.dispatch(vtk.Event{ key: `z`, ctrl: true })
	assert e.project.entities.len == 8
	assert e.project.entities[e.selected].id == group.id
	assert sphere.id in e.textures
	app.dispatch(vtk.Event{ key: `y`, ctrl: true })
	assert e.project.entities.len == 5
	assert sphere.id !in e.textures

	e.set_project(new_project(false), map[u32]v3d.Texture{}, '')
	app.dispatch(vtk.Event{ key: `v`, ctrl: true })
	assert e.project.entities.len == 3
	assert e.history.undo.len == 1
	app.clipboard_set('ordinary text')
	app.dispatch(vtk.Event{ key: `v`, ctrl: true })
	assert e.project.entities.len == 3
	assert e.history.undo.len == 1
}

fn test_history_restores_texture_and_render_settings() {
	mut app := vtk.new_app()
	app.rendering = vtk.RenderOptions{ backend: .memory }
	app.init() or { panic(err) }
	defer { app.fini() }
	mut e := &Editor{}
	e.set_project(new_project(true), {
		u32(2): checker_texture
	}, '')
	e.mount(mut app)
	e.select(1)
	app.after(0, fn (mut app vtk.App) {
		app.dispatch(vtk.Event{ key: int(vtk.Key.up) })
		app.dispatch(vtk.Event{ key: int(vtk.Key.enter) })
	})
	e.run_action(.texture, mut app)
	assert e.project.entities[1].texture_kind == .solid
	assert u32(2) !in e.textures
	e.run_action(.shadows, mut app)
	assert !e.project.render.shadows
	app.dispatch(vtk.Event{ key: `z`, ctrl: true })
	assert e.project.render.shadows
	assert e.project.entities[1].texture_kind == .solid
	app.dispatch(vtk.Event{ key: `z`, ctrl: true })
	assert e.project.entities[1].texture_kind == .checker
	assert e.textures[u32(2)].sample(0, 0) != e.textures[u32(2)].sample(0.13, 0)
	assert !e.modified()
}
