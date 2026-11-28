module main

import os
import v3d
import v3d.image

fn main() {
	path := os.args[1] or { 'cube.png' }
	render_cube(path) or {
		eprintln(err)
		exit(1)
	}
}

fn render_cube(path string) ! {
	scene := v3d.Scene{
		background: v3d.color(0.025, 0.03, 0.045)
		objects:    cube_faces()
	}
	camera := v3d.look_at(v3d.vec3(3, 2.5, 4), v3d.Vec3{}, v3d.Lens{ fov: 42 })
	mut frame := v3d.new_frame(480, 480)!
	frame.render(&scene, camera, v3d.PostProcess{})!

	mut output := image.Presenter{ path: path }
	frame.present(mut output)!
}

fn cube_faces() []v3d.Object {
	// The cube spans -1 to +1 on every axis, with its front at +Z.
	front_bottom_left := v3d.vec3(-1, -1, 1)
	front_bottom_right := v3d.vec3(1, -1, 1)
	front_top_left := v3d.vec3(-1, 1, 1)
	front_top_right := v3d.vec3(1, 1, 1)
	back_bottom_left := v3d.vec3(-1, -1, -1)
	back_bottom_right := v3d.vec3(1, -1, -1)
	back_top_left := v3d.vec3(-1, 1, -1)
	back_top_right := v3d.vec3(1, 1, -1)

	red := v3d.color(0.86, 0.07, 0.045)
	green := v3d.color(0.09, 0.70, 0.20)
	blue := v3d.color(0.08, 0.20, 0.85)
	cyan := v3d.color(0.035, 0.57, 0.68)
	yellow := v3d.color(0.94, 0.68, 0.08)
	purple := v3d.color(0.55, 0.13, 0.75)

	return [
		cube_face(1, red, [front_bottom_left, front_bottom_right, front_top_right, front_top_left]!),
		cube_face(2, green, [back_bottom_right, back_bottom_left, back_top_left, back_top_right]!),
		cube_face(3, blue, [back_bottom_left, front_bottom_left, front_top_left, back_top_left]!),
		cube_face(4, cyan, [front_bottom_right, back_bottom_right, back_top_right, front_top_right]!),
		cube_face(5, yellow, [front_top_left, front_top_right, back_top_right, back_top_left]!),
		cube_face(6, purple, [back_bottom_left, back_bottom_right, front_bottom_right,
			front_bottom_left]!),
	]
}

// Corners run counterclockwise when viewed from outside the cube.
fn cube_face(id u32, color v3d.Color, corners [4]v3d.Vec3) v3d.Object {
	a, b, c, d := corners[0], corners[1], corners[2], corners[3]
	return v3d.Object{
		id:       id
		mesh:     v3d.Mesh{ triangles: [v3d.face(a, b, c), v3d.face(a, c, d)] }
		material: v3d.Material{ color: color, unlit: true }
	}
}
