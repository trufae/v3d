module main

import crypto.rand

$if !v3d_vtk_plugin ? {
	fn main() {
		run() or {
			eprintln(err)
			exit(1)
		}
	}
}

fn run() ! {
	$if v3d_sdl ? {
		run_sdl_flight()!
	} $else $if v3d_vui ? {
		run_vui_flight()!
	} $else $if v3d_vtk ? {
		run_vtk_flight()!
	} $else {
		run_terminal_flight()!
	}
}

fn fresh_seed() !u64 {
	return rand.int_u64(u64(0xffffffffffffffff))
}
