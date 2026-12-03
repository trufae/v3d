module main

import os

$if vtk3d_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

fn main() {
	run_editor() or {
		eprintln('vtk3d: ${err.msg()}')
		exit(1)
	}
}

fn run_editor() ! {
	args := os.args[1..]
	if args.len == 1 && args[0] in ['-h', '--help'] {
		println('Usage: vtk3d [scene.vtk3d]')
		return
	}
	if args.len > 1 {
		return error('Usage: vtk3d [scene.vtk3d]')
	}
	mut editor := &Editor{}
	if args.len == 1 {
		project, textures := load_project(args[0])!
		editor.set_project(project, textures, os.abs_path(args[0]))
	} else {
		editor.set_project(new_project(true), {
			u32(2): checker_texture
		}, '')
	}
	mut app := vtk.new_app()
	defer {
		$if vtk3d_shared ? {
			app.fini()
		}
	}
	$if vtk3d_shared ? {
		app.set_dark_theme()
	} $else {
		app.theme = vtk.theme_preset(.dark)
	}
	app.init()!
	app.set_mouse_motion(false)
	editor.mount(mut app)
	app.run()!
}
