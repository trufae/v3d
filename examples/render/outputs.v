module main

import strconv

$if v3d_stiv ? {
	import os
	import term
	import v3d.stiv
} $else $if !v3d_sdl ?&& !v3d_vui ? {
	import v3d.image
}

$if v3d_stiv ? {
	const usage = 'Usage: stiv [--once|--interactive] [--256] [braille|fg|mono|ascii|ascii-color|ascii-bg|blocks|gray-blocks] [seconds]'

	fn run(args []string) ! {
		mut flag := ''
		mut depth := stiv.ColorDepth.truecolor
		mut first := 0
		for first < args.len {
			match args[first] {
				'--once', '--interactive' {
					if flag != '' {
						return error(usage)
					}
					flag = args[first]
				}
				'--256' { depth = .ansi256 }
				else { break }
			}
			first++
		}
		params := args[first..]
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
			'blocks' { stiv.Mode.blocks }
			'gray-blocks' { stiv.Mode.blocks_gray }
			else { return error(usage) }
		}
		seconds := if params.len == 2 { strconv.atof64(params[1])! } else { 0.0 }
		if flag != '--once' {
			if os.is_atty(0) > 0 && os.is_atty(1) > 0 && os.getenv('TERM') != 'dumb' {
				run_stiv_viewer(mode, depth, seconds)!
				return
			}
			if flag == '--interactive' {
				return error('interactive STIV requires a terminal on stdin and stdout')
			}
		}
		columns, rows := term.get_terminal_size()
		width, height := stiv_frame_size(columns, rows - 1, mode)
		frame := snapshot(width, height, seconds)!
		mut output := stiv.Presenter{ mode: mode, color_depth: depth }
		frame.present(mut output)!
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
