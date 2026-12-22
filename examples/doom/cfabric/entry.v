module main

import os

const usage = 'cfabric-doom -iwad PATH [Doom options]
  Play in the Vit terminal. Press Ctrl-C to quit.
  --no-lights  --no-shadows  --no-fog  --no-smoke  --no-reflections'

fn run() ! {
	if os.args.len == 1 || os.args[1] in ['-h', '--help'] {
		println(usage)
		return
	}
	options := parse_options(os.args[1..], '')!
	if options.frontend !in [.automatic, .terminal] {
		return error('cfabric-doom only supports the Vit terminal')
	}
	mut renderer := prepare_doom(options, doom_screen_width, doom_screen_height)!
	play_terminal(mut renderer)!
}
