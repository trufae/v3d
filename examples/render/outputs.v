module main

import strconv

$if v3d_stiv ? {
	import examples.stivsettings
	import os
	import term
	import v3d.stiv
	import vit
} $else $if !v3d_sdl ?&& !v3d_vui ? {
	import v3d.image
}

$if v3d_stiv ? {
	const usage = 'Usage: stiv [--once|--interactive] [--stereo] [--256] [braille|fg|mono|ascii|ascii-color|ascii-bg|blocks|gray-blocks] [seconds]'

	fn run(args []string) ! {
		mut flag := ''
		mut stereo := false
		mut depth := vit.ColorDepth.truecolor
		mut first := 0
		for first < args.len {
			match args[first] {
				'--once', '--interactive' {
					if flag != '' {
						return error(usage)
					}
					flag = args[first]
				}
				'--stereo' { stereo = true }
				'--256' { depth = .ansi256 }
				else { break }
			}
			first++
		}
		params := args[first..]
		if params.len > 2 {
			return error(usage)
		}
		name := params[0] or { 'braille' }
		mode := stivsettings.modes[name] or { return error(usage) }
		seconds := if params.len == 2 { strconv.atof64(params[1])! } else { 0.0 }
		interactive := flag != '--once' && os.is_atty(0) > 0 && os.is_atty(1) > 0
			&& os.getenv('TERM') != 'dumb'
		if flag == '--interactive' && !interactive {
			return error('interactive STIV requires a terminal on stdin and stdout')
		}
		mut viewer := new_stiv_viewer(mode, depth, seconds, stereo)!
		if interactive {
			viewer.run()!
			return
		}
		columns, rows := term.get_terminal_size()
		viewer.render(columns, rows - 1)!
		mut output := stiv.Presenter{ mode: mode, color_depth: depth }
		viewer.frame.present(mut output)!
	}
} $else $if v3d_sdl ? {
	const usage = 'Usage: sdl [seconds]'

	fn run(args []string) ! {
		if args.len > 1 {
			return error(usage)
		}
		seconds := if args.len == 1 { strconv.atof64(args[0])! } else { 0.0 }
		run_sdl_viewer(seconds)!
	}
} $else $if v3d_vui ? {
	const usage = 'Usage: vui [seconds]'

	fn run(args []string) ! {
		if args.len > 1 {
			return error(usage)
		}
		seconds := if args.len == 1 { strconv.atof64(args[0])! } else { 0.0 }
		run_vui_viewer(seconds)!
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
