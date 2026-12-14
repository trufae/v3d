module main

import os
import stbi
import time
import v3d

#include "doomkeys.h"
#include "@VMODROOT/examples/doom/wad/host.h"

fn C.doomgeneric_Create(argc int, argv &&char)
fn C.doomgeneric_Tick()

// Doom keeps argv for its lifetime, so the host hands it stable C copies.
fn C.strdup(text &char) &char

__global C.DG_ScreenBuffer &u32

__global (
	doom_args        []string
	doom_argv        []&char
	doom_clock       time.StopWatch
	doom_keys        []DoomKey
	doom_key_cursor  int
	doom_key_presses [256]bool
)

struct DoomKey {
	code u8
	down bool
}

enum Frontend {
	terminal
	window
	blit
	snapshot
	blit_snapshot
}

struct Options {
mut:
	frontend       Frontend
	iwad           string
	wads           []string
	engine         []string
	snapshot       string
	no_lights      bool
	no_shadows     bool
	no_fog         bool
	no_smoke       bool
	no_reflections bool
}

const usage = "v3d-doom - Doom rendered as a v3d scene
  --terminal           play in the terminal through stiv (default)
  --window             play in a native window, rendered by v3d
  --blit               native window showing Doom's own framebuffer (reference)
  --snapshot PATH      render one v3d frame to a PNG file
  --blit-snapshot PATH save Doom's framebuffer to a PNG file
  --no-lights          use the WAD's sector lighting alone
  --no-shadows         keep point lights but disable cast shadows
  --no-fog             disable distance fog
  --no-smoke           disable local smoke and mist
  --no-reflections     disable floor reflections
  -iwad PATH           IWAD to load (required)
  other arguments are passed to Doom, for example -warp 1 1"

fn main() {
	run() or {
		eprintln(err)
		exit(1)
	}
}

fn run() ! {
	if os.args.len == 1 || os.args[1] in ['-h', '--help'] {
		println(usage)
		return
	}
	options := parse_options(os.args[1..])!
	mut paths := [options.iwad]
	paths << options.wads
	mut renderer := new_renderer(paths, 320, 200)!
	renderer.settings = DoomSettings{
		lights:      !options.no_lights
		shadows:     !options.no_shadows
		fog:         !options.no_fog
		smoke:       !options.no_smoke
		reflections: !options.no_reflections
	}
	start_engine(options.engine)
	match options.frontend {
		.terminal {
			play_terminal(mut renderer)!
		}
		.window {
			play_window(mut renderer)!
		}
		.blit {
			play_blit()!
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
		.blit_snapshot {
			for _ in 0 .. 6 {
				C.doomgeneric_Tick()
			}
			write_blit_snapshot(options.snapshot)!
		}
	}
}

fn parse_options(args []string) !Options {
	mut options := Options{}
	mut engine := []string{cap: args.len}
	mut index := 0
	for index < args.len {
		arg := args[index]
		match arg {
			'--terminal', '--play' {
				options.frontend = .terminal
				index++
			}
			'--window' {
				options.frontend = .window
				index++
			}
			'--blit' {
				options.frontend = .blit
				index++
			}
			'--no-lights' {
				options.no_lights = true
				index++
			}
			'--no-shadows' {
				options.no_shadows = true
				index++
			}
			'--no-fog' {
				options.no_fog = true
				index++
			}
			'--no-smoke' {
				options.no_smoke = true
				index++
			}
			'--no-reflections' {
				options.no_reflections = true
				index++
			}
			'--snapshot' {
				if index + 1 >= args.len || os.file_ext(args[index + 1]).to_lower() != '.png' {
					return error('--snapshot needs a PNG path')
				}
				options.frontend = .snapshot
				options.snapshot = args[index + 1]
				index += 2
			}
			'--blit-snapshot' {
				if index + 1 >= args.len || os.file_ext(args[index + 1]).to_lower() != '.png' {
					return error('--blit-snapshot needs a PNG path')
				}
				options.frontend = .blit_snapshot
				options.snapshot = args[index + 1]
				index += 2
			}
			else {
				engine << arg
				index++
			}
		}
	}

	index = 0
	for index < engine.len {
		arg := engine[index]
		if arg == '-iwad' {
			if index + 1 >= engine.len {
				return error('-iwad needs a path')
			}
			options.iwad = engine[index + 1]
			index += 2
			continue
		}
		if arg == '-file' {
			index++
			for index < engine.len && !engine[index].starts_with('-') {
				options.wads << engine[index]
				index++
			}
			continue
		}
		index++
	}
	if options.iwad == '' || !os.is_file(options.iwad) {
		return error('pass -iwad followed by an existing WAD file')
	}
	options.engine = engine
	return options
}

fn start_engine(args []string) {
	// Doom retains argv for the lifetime of the game.
	mut engine_args := [os.args[0]]
	engine_args << args
	doom_args = engine_args.clone()
	doom_argv = []&char{cap: engine_args.len + 1}
	for arg in doom_args {
		doom_argv << C.strdup(&char(arg.str))
	}
	doom_argv << unsafe { &char(nil) }
	C.doomgeneric_Create(engine_args.len, &doom_argv[0])
}

fn push_doom_key(code u8, down bool) {
	doom_keys << DoomKey{code, down}
}

fn write_snapshot(path string, frame &v3d.Frame) ! {
	rgb := frame.rgb()
	if rgb.len == 0 {
		return error('the v3d frame is empty')
	}
	stbi.stbi_write_png(path, frame.width, frame.height, 3, unsafe { &rgb[0] }, frame.width * 3)!
}

fn write_blit_snapshot(path string) ! {
	width := int(C.DOOMGENERIC_RESX)
	height := int(C.DOOMGENERIC_RESY)
	mut rgb := []u8{len: width * height * 3}
	read_framebuffer(mut rgb)
	stbi.stbi_write_png(path, width, height, 3, unsafe { &rgb[0] }, width * 3)!
}

fn read_framebuffer(mut rgb []u8) {
	for i in 0 .. rgb.len / 3 {
		pixel := unsafe { C.DG_ScreenBuffer[i] }
		rgb[i * 3] = u8(pixel >> 16)
		rgb[i * 3 + 1] = u8(pixel >> 8)
		rgb[i * 3 + 2] = u8(pixel)
	}
}

@[export: 'DG_Init']
fn doom_init() {
	doom_clock = time.new_stopwatch()
}

@[export: 'DG_DrawFrame']
fn doom_draw_frame() {
	// The v3d scene does not read Doom's software framebuffer.
}

@[export: 'DG_SleepMs']
fn doom_sleep(ms u32) {
	time.sleep(time.Duration(ms) * time.millisecond)
}

@[export: 'DG_GetTicksMs']
fn doom_ticks() u32 {
	return u32(doom_clock.elapsed().milliseconds())
}

// Doom passes a C int pointer, which stays 32-bit on hosts with 64-bit V ints.
@[export: 'DG_GetKey']
fn doom_get_key(pressed &i32, code &u8) int {
	if doom_key_cursor == doom_keys.len {
		doom_keys.clear()
		doom_key_cursor = 0
		doom_key_presses = [256]bool{}
		return 0
	}
	key := doom_keys[doom_key_cursor]
	if !key.down && doom_key_presses[key.code] {
		// Let the engine consume the press for one poll before releasing a tap.
		doom_key_presses = [256]bool{}
		return 0
	}
	doom_key_cursor++
	if key.down {
		doom_key_presses[key.code] = true
	} else {
		// ANSI Doom ends its poll after a release.
		doom_key_presses = [256]bool{}
	}
	unsafe {
		*pressed = i32(key.down)
		*code = key.code
	}
	return 1
}

@[export: 'v3d_doom_make_dir']
fn doom_make_dir(path &char) int {
	os.mkdir_all(unsafe { cstring_to_vstring(path) }) or { return -1 }
	return 0
}
