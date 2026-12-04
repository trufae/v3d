module main

import os

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

fn main() {
	vtk.run_program(os.args[1..], app_info, fn (args []string) {
		run_editor(args) or {
			eprintln('vtk-tender: ${err.msg()}')
			exit(1)
		}
	})
}

fn run_editor(args []string) ! {
	if args.len == 1 && args[0] in ['-h', '--help'] {
		println('Usage: vtk-tender [scene.vtk3d]')
		return
	}
	if args.len > 1 {
		return error('Usage: vtk-tender [scene.vtk3d]')
	}
	mut path := ?string(none)
	if args.len == 1 {
		path = args[0]
	}
	mut editor := new_editor(path)!
	mut app := vtk.new_app()
	defer {
		$if vtk_tender_shared ? {
			app.fini()
		}
	}
	$if vtk_tender_shared ? {
		app.set_dark_theme()
		app.set_copy_shortcut()
	} $else {
		app.theme = vtk.theme_preset(.dark)
		app.ctrl_c = .copy
	}
	app.init()!
	app.set_mouse_motion(false)
	editor.mount(mut app)
	app.maximize(mut editor.window)
	app.run()!
}
