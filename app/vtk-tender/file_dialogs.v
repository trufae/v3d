module main

import os

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

fn (e &Editor) directory() string {
	return if e.path == '' { os.getwd() } else { os.dir(e.path) }
}

fn (e &Editor) choose_destination(mut app vtk.App, title string, initial string, extension string) ?string {
	chosen := app.file_save_for(e.window, title, initial)?
	path := os.abs_path(if os.file_ext(chosen).to_lower() == extension {
		chosen
	} else {
		chosen + extension
	})
	if os.exists(path) && !app.confirm_for(e.window, title, 'Replace ${os.file_name(path)}?') {
		return none
	}
	return path
}

fn (mut e Editor) save(mut app vtk.App, pick_path bool) bool {
	mut path := e.path
	if pick_path || path == '' {
		initial := if path == '' { os.join_path(e.directory(), 'scene.vtk3d') } else { path }
		path = e.choose_destination(mut app, 'Save Scene', initial, '.vtk3d') or { return false }
	}
	save_project(path, &e.project) or {
		app.msgbox_for(e.window, 'Save Scene', err.msg())
		return false
	}
	e.path = path
	e.history.saved_revision = e.history.revision
	e.refresh_title()
	app.notify('Saved ${os.file_name(path)}', 2000)
	return true
}

fn (mut e Editor) confirm_replacement(mut app vtk.App) bool {
	if !e.modified() {
		return true
	}
	choice := app.choice_for(e.window, 'Save changes to this scene?', ['Save', 'Discard', 'Cancel'], 3)
	return choice == 1 || (choice == 0 && e.save(mut app, false))
}
