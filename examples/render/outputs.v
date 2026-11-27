module main

import strconv

$if v3d_stiv ? {
	import term
	import v3d.stiv
} $else $if v3d_sdl ? {
	import v3d.sdl
} $else $if v3d_vui ? {
	import gg
	import ui
	import v3d.vui
} $else {
	import v3d.image
}

$if v3d_stiv ? {
	const usage = 'Usage: stiv [--interactive] [braille|fg|mono|ascii|ascii-color|ascii-bg] [seconds]'

	fn run(args []string) ! {
		interactive := args.len > 0 && args[0] == '--interactive'
		params := if interactive { args[1..] } else { args }
		if params.len > 2 {
			return error(usage)
		}
		mode := match params[0] or { 'braille' } {
			'braille' { stiv.Mode.braille }
			'fg' { stiv.Mode.braille_foreground }
			'mono' { stiv.Mode.braille_mono }
			'ascii' { stiv.Mode.ascii }
			'ascii-color' { stiv.Mode.ascii_color }
			'ascii-bg' { stiv.Mode.ascii_background }
			else { return error(usage) }
		}
		seconds := if params.len == 2 { strconv.atof64(params[1])! } else { 0.0 }
		if interactive {
			run_stiv_viewer(mode, seconds)!
			return
		}
		columns, rows := term.get_terminal_size()
		width, height := stiv_frame_size(columns, rows - 1, mode)
		frame := snapshot(width, height, seconds)!
		mut output := stiv.Presenter{ mode: mode }
		frame.present(mut output)!
	}
} $else $if v3d_sdl ? {
	const usage = 'Usage: sdl [seconds]'

	fn run(args []string) ! {
		if args.len > 1 {
			return error(usage)
		}
		seconds := if args.len == 1 { strconv.atof64(args[0])! } else { 0.0 }
		frame := snapshot(demo_width, demo_height, seconds)!
		mut window := sdl.open('V3D · SDL2', 960, 640)!
		defer { window.close() }
		frame.present(mut window)!
		window.wait_until_closed()!
	}
} $else $if v3d_vui ? {
	const usage = 'Usage: vui [seconds]'

	fn run(args []string) ! {
		if args.len > 1 {
			return error(usage)
		}
		seconds := if args.len == 1 { strconv.atof64(args[0])! } else { 0.0 }
		frame := snapshot(demo_width, demo_height, seconds)!
		mut viewport := &vui.Presenter{}
		frame.present(mut viewport)!
		window := ui.window(
			title:    'V3D · V UI'
			width:    960
			height:   640
			bg_color: gg.black
			layout:   ui.column(
				widths:   [ui.stretch]
				heights:  [ui.stretch]
				children: [viewport.canvas('scene')]
			)
		)
		ui.run(window)
	}
} $else {
	const usage = 'Usage: image [output.ppm|output.png|output.jpg] [seconds]'

	fn run(args []string) ! {
		if args.len > 2 {
			return error(usage)
		}
		path := args[0] or { 'v3d.ppm' }
		seconds := if args.len == 2 { strconv.atof64(args[1])! } else { 0.0 }
		frame := snapshot(demo_width, demo_height, seconds)!
		mut output := image.Presenter{ path: path }
		frame.present(mut output)!
	}
}
