module main

import os
import stbi
import time
import v3d

const usage = "v3d-doom - Doom rendered as a v3d scene
  --terminal           play in the terminal through stiv (default)
  --window             play in a native window, rendered by v3d
  --snapshot PATH      render one v3d frame to a PNG file
  --no-lights          use the WAD's sector lighting alone
  --no-shadows         keep point lights but disable cast shadows
  --no-fog             disable distance fog
  --no-smoke           disable local smoke and mist
  --no-reflections     disable floor reflections
  -iwad PATH           IWAD to load (required)
  other arguments are passed to Doom, for example -warp 1 1"

fn run() ! {
	if os.args.len == 1 || os.args[1] in ['-h', '--help'] {
		println(usage)
		return
	}
	options := parse_options(os.args[1..], '')!
	mut renderer := prepare_doom(options, doom_screen_width, doom_screen_height)!
	match options.frontend {
		.automatic, .terminal {
			play_terminal(mut renderer)!
		}
		.window {
			play_window(mut renderer)!
		}
		.snapshot {
			renderer.resize(640, 400)!
			mut start := time.new_stopwatch()
			renderer.advance(400)!
			// Give the raised weapon time to reach its resting position.
			for _ in 0 .. 20 {
				C.doomgeneric_Tick()
			}
			advance_ms := f64(start.elapsed()) / time.millisecond
			start.restart()
			renderer.render()!
			render_ms := f64(start.elapsed()) / time.millisecond
			eprintln('v3d-doom: ${renderer.map_name} sectors=${renderer.heights.len} objects=${renderer.objects} triangles=${renderer.triangles} advance=${advance_ms:.0f}ms render=${render_ms:.1f}ms')
			write_snapshot(options.snapshot, &renderer.frame)!
		}
	}
}

fn write_snapshot(path string, frame &v3d.Frame) ! {
	rgb := frame.rgb()
	if rgb.len == 0 {
		return error('the v3d frame is empty')
	}
	stbi.stbi_write_png(path, frame.width, frame.height, 3, unsafe { &rgb[0] }, frame.width * 3)!
}
