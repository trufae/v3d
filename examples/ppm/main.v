module main

import examples.demo
import os
import strconv
import v3d

struct Ppm {
	path string
}

fn (mut p Ppm) present(frame &v3d.Frame) ! {
	mut file := os.create(p.path)!
	defer { file.close() }
	file.write_string('P6\n${frame.width} ${frame.height}\n255\n')!
	file.write(frame.rgb())!
}

fn main() {
	write_scene() or {
		eprintln(err)
		exit(1)
	}
}

fn write_scene() ! {
	path := if os.args.len > 1 { os.args[1] } else { 'v3d.ppm' }
	seconds := if os.args.len > 2 { strconv.atof64(os.args[2])! } else { 0.0 }
	mut frame := v3d.new_frame(480, 320)!
	mut scene := demo.scene()!
	scene.animate(seconds)
	frame.render(&scene, demo.camera(), v3d.PostProcess{})!
	mut ppm := Ppm{ path: path }
	frame.present(mut ppm)!
}
