module main

import examples.demo
import os
import v3d

const demo_width = 480
const demo_height = 320

fn main() {
	args := os.args[1..]
	if args.len == 1 && args[0] in ['-h', '--help'] {
		println(usage)
		return
	}
	run(args) or {
		eprintln(err)
		exit(1)
	}
}

fn snapshot(width int, height int, seconds f64) !v3d.Frame {
	mut frame := v3d.new_frame(width, height)!
	mut scene := demo.scene()!
	scene.animate(seconds)
	frame.render(&scene, demo.camera(), v3d.PostProcess{})!
	return frame
}
