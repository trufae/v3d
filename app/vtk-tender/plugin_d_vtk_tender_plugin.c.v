module main

import os
import vtkshared

@[export: 'vtk_plugin_open_v1']
fn plugin_open(handle &C.vtk_app, argc i32, argv &&char, directory &char) {
	mut app := vtkshared.borrow_app(handle)
	if argc > 1 {
		app.notify('Usage: vtk-tender [scene.vtk3d]', 4000)
		return
	}
	mut path := ?string(none)
	if argc == 1 {
		filename := unsafe { cstring_to_vstring(argv[0]) }
		path = if os.is_abs_path(filename) {
			filename
		} else {
			os.join_path(unsafe { cstring_to_vstring(directory) }, filename)
		}
	}
	mut editor := new_editor(path) or {
		app.notify('VTK Tender: ${err.msg()}', 4000)
		return
	}
	editor.mount(mut app)
	app.release_on_destroy(editor.window)
}
