module main

import math
import v3d

fn sample(frame &v3d.Frame, x int, y int) [3]u8 {
	rgb := frame.rgb()
	i := (y * frame.width + x) * 3
	return [rgb[i], rgb[i + 1], rgb[i + 2]]!
}

fn triangle(depth f32) v3d.Triangle {
	return v3d.face(v3d.vec3(-2, -2, -depth), v3d.vec3(2, -2, -depth), v3d.vec3(0, 2, -depth))
}

fn test_projection_depth_and_resize() {
	mut frame := v3d.new_frame(80, 60)!
	camera := v3d.look_at(v3d.vec3(0, 0, 5), v3d.Vec3{}, v3d.Lens{})
	frame.begin(camera, v3d.Color{})!
	p := frame.project(v3d.Vec3{}) or { panic('origin is visible') }
	assert p.x == 40 && p.y == 30 && p.depth == 5
	assert frame.project(v3d.vec3(0, 0, 6)) == none

	frame.draw_triangle(triangle(0), v3d.Material{}, 7)
	frame.draw_triangle(triangle(1), v3d.Material{}, 8)
	assert (frame.pick(40, 30) or { panic('missing triangle') }).object_id == 7
	frame.draw_triangle(triangle(-1), v3d.Material{}, 0)
	hit := frame.pick(40, 30) or { panic('missing foreground') }
	assert hit.object_id == 0 && math.abs(hit.depth - 4) < 1e-5
	assert frame.pick(-1, 0) == none
	assert frame.pick(0, 0) == none
	frame.resize(-1, 2) or { assert frame.width == 80 && frame.height == 60 }
	frame.resize(33, 17)!
	assert frame.rgb().len == 33 * 17 * 3
	assert frame.pick(16, 8) == none
}

fn test_frustum_clips_triangles_and_lines() {
	mut frame := v3d.new_frame(80, 60)!
	camera := v3d.Camera{ lens: v3d.Lens{ near: 0.5, far: 6 } }
	frame.begin(camera, v3d.Color{})!
	face := v3d.face(v3d.vec3(-2, -2, -0.1), v3d.vec3(2, -2, -2), v3d.vec3(0, 2, -2))
	frame.draw_triangle(face, v3d.Material{}, 1)
	assert (frame.pick(40, 30) or { panic('near-clipped triangle vanished') }).object_id == 1
	frame.draw_triangle(triangle(7), v3d.Material{}, 2)
	assert frame.project(v3d.vec3(0, 0, -7)) == none
	frame.draw_line(v3d.vec3(-1e8, 0, -1), v3d.vec3(1e8, 0, -1), 1, v3d.Stroke{ object_id: 3 })
	for x in [0, 40, 79] {
		assert (frame.pick(x, 30) or { panic('long line did not reach screen edge') }).object_id == 3
	}
	frame.draw_point(v3d.vec3(0, 0, -0.75), 0, v3d.Stroke{ object_id: 4, additive: true })
	assert (frame.pick(40, 30) or { panic('missing line') }).object_id == 3
	frame.draw_point(v3d.vec3(0, 0, -0.75), 0, v3d.Stroke{ object_id: 4 })
	assert (frame.pick(40, 30) or { panic('missing point') }).object_id == 4
}

fn test_perspective_correct_shader_attributes() {
	mut frame := v3d.new_frame(100, 100)!
	frame.begin(v3d.Camera{ lens: v3d.Lens{ fov: 90 } }, v3d.Color{})!
	// At the center the projected barycentric weights are near 1/3, 1/3, 1/3.
	// The vertex carrying u=1 is three times farther away.
	t := v3d.face(v3d.vec3(-1, -1, -2), v3d.vec3(3, -3, -6), v3d.vec3(0, 1, -1))
	frame.draw_triangle(t, v3d.Material{
		shader: fn (f v3d.Fragment, _ v3d.Color) v3d.Color {
			return v3d.color(f.u, f.v, 0)
		}
	}, 5)
	frame.finish(v3d.PostProcess{})
	pixel := sample(&frame, 50, 50)
	// Perspective correction gives u about 0.10 and v about 0.60.
	assert pixel[0] >= 64 && pixel[0] <= 67
	assert pixel[1] >= 154 && pixel[1] <= 158
}

fn test_scene_shaders_lights_fog_and_transform() {
	mut frame := v3d.new_frame(64, 48)!
	mesh := v3d.Mesh{ triangles: [triangle(0)] }
	tint := v3d.color(0.5, 0, 0)
	mut scene := v3d.Scene{
		ambient: v3d.Color{}
		objects: [v3d.Object{
			id:        12
			mesh:      mesh
			transform: v3d.Transform{ position: v3d.vec3(0, 0, -3), scale: 2 }
			material:  v3d.Material{
				shader: fn [tint] (f v3d.Fragment, base v3d.Color) v3d.Color {
					return if f.object_id == 12 && f.normal.z > 0.99 {
						base.multiply(tint)
					} else {
						v3d.Color{}
					}
				}
			}
		}]
	}
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert sample(&frame, 32, 24) == [u8(0), 0, 0]!
	scene.lights << v3d.Light{ direction: v3d.vec3(0, 0, 8) }
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	red := sample(&frame, 32, 24)[0]
	assert red == 147
	scene.lights << v3d.Light{ kind: .point, position: v3d.vec3(0, 0, -1), range: 6 }
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert sample(&frame, 32, 24)[0] > red
	unfogged := sample(&frame, 32, 24)
	scene.fog = v3d.Fog{ color: v3d.color(0, 0, 1), density: 1 }
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert sample(&frame, 32, 24)[2] > 175
	assert sample(&frame, 32, 24)[0] < 5
	assert (frame.pick(32, 24) or { panic('missing object') }).object_id == 12
	frame.render_with_options(&scene, v3d.Camera{}, v3d.RenderOptions{ fog: false })!
	assert sample(&frame, 32, 24) == unfogged
}

fn test_texture_repeat_and_bloom() {
	texture := v3d.texture(2, 1, [u8(255), 0, 0, 0, 255, 0])!
	assert texture.sample(0.1, 0).r == 1
	assert texture.sample(-0.1, 0).g == 1
	assert texture.sample(-1e-30, 0).g == 1
	assert texture.sample(1.1, 0).r == 1
	mut frame := v3d.new_frame(9, 9)!
	frame.begin(v3d.Camera{}, v3d.Color{})!
	frame.draw_point(v3d.vec3(0, 0, -2), 0, v3d.Stroke{ color: v3d.color(100, 1, 0.1) })
	frame.finish(v3d.PostProcess{ bloom: 1 })
	assert sample(&frame, 3, 4)[0] > 0
	frame.finish(v3d.PostProcess{})
	assert sample(&frame, 3, 4)[0] == 0
	pixel := sample(&frame, 4, 4)
	assert pixel[0] > 250 && pixel[1] < 30 && pixel[2] < 10
}

struct Capture {
mut:
	pixels int
}

fn (mut p Capture) present(frame &v3d.Frame) ! {
	p.pixels = frame.rgb().len / 3
}

fn test_compile_time_presenter() {
	frame := v3d.new_frame(3, 2)!
	mut presenter := Capture{}
	frame.present(mut presenter)!
	assert presenter.pixels == 6
}

fn test_render_accepts_full_options_and_legacy_post_process() ! {
	mut f := v3d.new_frame(8, 8)!
	scene := v3d.Scene{background: v3d.color(1, 0, 0)}
	post := v3d.PostProcess{exposure: 2}
	f.render(&scene, v3d.Camera{}, post)!
	before := f.rgb().clone()
	options := v3d.RenderOptions{post_process: post}
	f.render(&scene, v3d.Camera{}, options)!
	assert f.rgb() == before
	f.render_with_options(&scene, v3d.Camera{}, options)!
	assert f.rgb() == before
}

fn test_advertised_dimensions_and_clamped_strokes() ! {
	mut f := v3d.new_frame(v3d.max_dimension, 1)!
	if _ := v3d.new_frame(v3d.max_dimension + 1, 1) { assert false }
	if _ := v3d.grid(1, 1, v3d.max_subdivisions + 1, 1) { assert false }
	f.resize(41, 41)!
	point := v3d.vec3(0, 0, -2)
	f.begin(v3d.Camera{}, v3d.Color{})!
	f.draw_point(point, 100, v3d.Stroke{})
	assert f.pick(20 + v3d.max_point_radius, 20) != none
	assert f.pick(21 + v3d.max_point_radius, 20) == none
	f.begin(v3d.Camera{}, v3d.Color{})!
	f.draw_line(point, point, 100, v3d.Stroke{})
	assert f.pick(20, 20 + v3d.max_line_radius) != none
	assert f.pick(20, 21 + v3d.max_line_radius) == none
}

fn test_box_shared_diagonal_has_no_hole() ! {
	scene := v3d.Scene{objects: [v3d.Object{id: 1, mesh: v3d.box(v3d.vec3(1, 1, 1))}]}
	mut frame := v3d.new_frame(17, 17)!
	camera := v3d.look_at(v3d.vec3(0, 0, 3), v3d.Vec3{}, v3d.Lens{})
	frame.render(&scene, camera, v3d.RenderOptions{})!
	for y in 6 .. 11 {
		for x in 6 .. 11 {
			hit := frame.pick(x, y) or { return error('hole at ${x},${y}') }
			assert hit.object_id == 1 && math.abs(hit.depth - 2.5) < 0.0001
		}
	}
}
