module main

import os
import v3d.image

const render_width = 320
const render_height = 200
const usage = 'Relay Drift · V3D sector benchmark
  --snapshot PATH    Render the starting corridor to PNG, PPM or JPEG
  --bench FRAMES     Verify and time full and portal-culling submissions
  --play             Open the native viewer (make run)'

fn main() {
	run(os.args[1..]) or {
		eprintln(err)
		exit(1)
	}
}

fn run(args []string) ! {
	if args.len == 0 || args == ['--help'] || args == ['-h'] {
		println(usage)
		return
	}
	if args == ['--play'] {
		$if v3d_doom_window ? {
			play()!
			return
		} $else {
			return error('build the windowed example with make run')
		}
	}
	if args.len == 2 && args[0] == '--snapshot' {
		mut game := new_game(render_width, render_height)!
		game.level.gates[0].open = 1
		game.render(true)!
		mut output := image.Presenter{ path: args[1] }
		game.frame.present(mut output)!
		return
	}
	if args.len == 2 && args[0] == '--bench' {
		count := args[1].int()
		if count < 1 || count > 10000 || count.str() != args[1] {
			return error('frame count must be an integer from 1 to 10000')
		}
		benchmark(count)!
		return
	}
	return error(usage)
}
