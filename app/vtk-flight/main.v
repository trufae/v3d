module main

import os
import os.filelock
import vtk

fn main() {
	run() or {
		eprintln('vtk-flight: ${err.msg()}')
		exit(1)
	}
}

fn run() ! {
	args := os.args[1..]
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
	mut window := app.window('V3D Flight', 100, 34, application_id: 'v3d.flight')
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
