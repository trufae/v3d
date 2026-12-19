module main

import hash.crc32
import os
import stbi
import time
import v3d

const usage = "v3d-doom - Doom rendered as a v3d scene
  --terminal           play in the terminal through stiv (default)
  --window             play in a native window, rendered by v3d
  --snapshot PATH      render one v3d frame to a PNG file
  --bench FRAMES       time level rendering at 320×200 without a display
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
		.benchmark {
			benchmark_level(mut renderer, options.frames)!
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

fn benchmark_level(mut renderer DoomRenderer, frames int) ! {
	renderer.advance(400)!
	// Freeze the game once the weapon has risen. Each pitch change forces a redraw.
	for _ in 0 .. 100 {
		if C.v3d_doom_level_time() >= 24 { break }
		renderer.tick()
	}
	if C.v3d_doom_level_time() != 24 {
		return error('could not start the benchmark at level tic 24')
	}
	mut times := []u64{cap: frames}
	crc := crc32.new(crc32.ieee)
	mut checksum := u32(0)
	for i in 0 .. frames + 8 {
		renderer.set_pitch(0.06 * f32(i % 8 - 4))
		start := time.sys_mono_now()
		changed := renderer.render()!
		elapsed := time.sys_mono_now() - start
		if !changed || renderer.engine_screen { return error('expected a fresh level frame') }
		if i < 8 {
			checksum = crc.update(checksum, renderer.frame.rgb())
		} else {
			times << elapsed
		}
	}
	times.sort()
	median := f64(times[(frames - 1) / 2] + times[frames / 2]) / (2 * time.millisecond)
	p95 := f64(times[(frames * 95 - 1) / 100]) / time.millisecond
	edges := $if v3d_fixed_edges ? { 'fixed' } $else $if v3d_step_edges ? { 'step' } $else { 'direct' }
	println('v3d-doom: ${renderer.map_name} edges=${edges} workers=${doom_workers()} frames=${frames} median=${median:.2f}ms p95=${p95:.2f}ms crc32=${checksum:08x}')
}

fn write_snapshot(path string, frame &v3d.Frame) ! {
	rgb := frame.rgb()
	if rgb.len == 0 {
		return error('the v3d frame is empty')
	}
	stbi.stbi_write_png(path, frame.width, frame.height, 3, unsafe { &rgb[0] }, frame.width * 3)!
}
