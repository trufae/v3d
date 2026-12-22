module main

import os
import time

#include "doomkeys.h"
#include "@VMODROOT/examples/doom/wad/host.h"

fn C.v3d_doom_start(argc int, argv &&char)
fn C.doomgeneric_Tick()

// Doom keeps argv for its lifetime, so the host hands it stable C copies.
fn C.strdup(text &char) &char

fn C.v3d_doom_framebuffer() &u32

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
	automatic
	terminal
	window
	snapshot
	benchmark
}

struct Options {
mut:
	frontend       Frontend
	iwad           string
	wads           []string
	engine         []string
	snapshot       string
	frames         int
	no_lights      bool
	no_shadows     bool
	no_fog         bool
	no_smoke       bool
	no_reflections bool
}

fn main() {
	run() or {
		eprintln(err)
		exit(1)
	}
}

fn prepare_doom(options Options, width int, height int) !DoomRenderer {
	mut paths := [options.iwad]
	paths << options.wads
	mut renderer := new_renderer(paths, width, height)!
	renderer.settings = DoomSettings{
		lights:      !options.no_lights
		shadows:     !options.no_shadows
		fog:         !options.no_fog
		smoke:       !options.no_smoke
		reflections: !options.no_reflections
	}
	start_engine(options.engine)
	return renderer
}

fn parse_options(args []string, default_iwad string) !Options {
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
			'--bench' {
				count := args[index + 1] or { return error('--bench needs a frame count') }
				options.frames = count.int()
				if options.frames < 1 || options.frames > 10000 || options.frames.str() != count {
					return error('frame count must be an integer from 1 to 10000')
				}
				options.frontend = .benchmark
				index += 2
			}
			'--snapshot' {
				if index + 1 >= args.len || os.file_ext(args[index + 1]).to_lower() != '.png' {
					return error('--snapshot needs a PNG path')
				}
				options.frontend = .snapshot
				options.snapshot = args[index + 1]
				index += 2
			}
			else {
				if arg.starts_with('--') {
					return error('unknown v3d-doom option ${arg}')
				}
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
	if '-iwad' !in engine && default_iwad != '' {
		options.iwad = default_iwad
		engine << ['-iwad', default_iwad]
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
	C.v3d_doom_start(engine_args.len, &doom_argv[0])
}

fn push_doom_key(code u8, down bool) {
	doom_keys << DoomKey{code, down}
}

fn read_framebuffer(mut rgb []u8) {
	pixels := C.v3d_doom_framebuffer()
	for i in 0 .. rgb.len / 3 {
		pixel := unsafe { pixels[i] }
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
	// The host reads the framebuffer on demand for menus, maps and intermissions.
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
