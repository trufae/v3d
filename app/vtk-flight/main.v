module main

import os
import os.filelock
import v.vmod
import vtk

const app_info = vtk.AppInfo{
	name:        'V3D Flight'
	version:     project_version()
	icon:        '✈'
	description: 'Fly a plane in a terminal flight simulator'
	category:    'other'
}

fn project_version() string {
	manifest := vmod.decode(@VMOD_FILE) or { return 'unknown' }
	return manifest.version
}

fn main() {
	vtk.run_program(os.args[1..], app_info, fn (args []string) {
		run(args) or {
			eprintln('vtk-flight: ${err.msg()}')
			exit(1)
		}
	})
}

fn run(args []string) ! {
	if args == ['--help'] {
		println('Usage: vtk-flight [--fullscreen]')
		return
	}
	fullscreen := args == ['--fullscreen']
	if args.len != 0 && !fullscreen {
		return error('Usage: vtk-flight [--fullscreen]')
	}

	executable := $if windows { 'flight.exe' } $else { 'flight' }
	game := os.join_path(os.dir(os.real_path(os.executable())), executable)
	if in_desktop_session() {
		// Desktop already provided a terminal for the game.
		$if windows {
			code := os.system_args([game])
			if code < 0 {
				return error('Cannot start ${game}')
			}
			exit(code)
		} $else {
			os.execvp(game, [])!
		}
		return
	}

	mut app := vtk.new_app()
	app.desktop = false
	app.init()!
	defer { app.fini() }
	mut window := app.window(app_info.name, 100, 34, application_id: 'v3d.flight')
	mut help := window.add_menu('Help')
	help.menu_item('About', fn (mut item vtk.Ctl, mut app vtk.App) {
		owner := item.owner_window() or { return }
		app.about_app_for(owner, app_info)
	})
	area := window.content_rect()
	mut terminal := vtk.terminal(area.w, area.h,
		command:    [game]
		scrollback: 0
		on_exit:    fn (mut control vtk.Ctl, mut app vtk.App) {
			if mut window := control.owner_window() { app.close(mut window) }
		}
	)!
	window.add(mut terminal)
	app.set_focus(terminal)
	if fullscreen { app.set_fullscreen(mut window, true) }
	app.run()!
}

fn in_desktop_session() bool {
	session := os.getenv('VTK_DESKTOP_SESSION')
	if session == '' {
		return false
	}
	owner := os.join_path(session, 'owner')
	if !os.is_file(owner) {
		return false
	}
	mut lease := filelock.new_file(owner)
	if lease.try_acquire() {
		lease.release()
		return false
	}
	return true
}
