module main

import v3d

// A quad that exactly covers a 2x2 frame, with one texel per pixel.
fn cutout_quad(half f32) []v3d.Triangle {
	n := v3d.vec3(0, 0, 1)
	return [
		v3d.Triangle{
			a: v3d.Vertex{v3d.vec3(-half, half, -1), n, 0, 0}
			b: v3d.Vertex{v3d.vec3(half, half, -1), n, 1, 0}
			c: v3d.Vertex{v3d.vec3(half, -half, -1), n, 1, 1}
		},
		v3d.Triangle{
			a: v3d.Vertex{v3d.vec3(-half, half, -1), n, 0, 0}
			b: v3d.Vertex{v3d.vec3(half, -half, -1), n, 1, 1}
			c: v3d.Vertex{v3d.vec3(-half, -half, -1), n, 0, 1}
		},
	]
}

fn sample_pixel(frame &v3d.Frame, x int, y int) [3]u8 {
	rgb := frame.rgb()
	at := (y * frame.width + x) * 3
	return [rgb[at], rgb[at + 1], rgb[at + 2]]!
}

fn test_alpha_test_discards_transparent_texels() {
	mut frame := v3d.new_frame(2, 2)!
	camera := v3d.Camera{
		lens: v3d.Lens{
			near: 0.1
			far:  10
		}
	}
	frame.begin(camera, v3d.Color{})!
	rgb := []u8{len: 2 * 2 * 3, init: 255}
	mut alpha := []u8{len: 4}
	alpha[0] = 255
	texture := v3d.texture_alpha(2, 2, rgb, alpha)!
	mut scene := v3d.Scene{}
	scene.objects << v3d.Object{
		mesh:     v3d.Mesh{
			triangles: cutout_quad(0.577350269)
		}
		material: v3d.Material{
			texture:    texture
			unlit:      true
			alpha_test: 0.5
		}
	}
	frame.render_with_options(&scene, camera, v3d.RenderOptions{})!
	// Only the top-left texel is opaque; the rest keeps the background.
	assert sample_pixel(&frame, 0, 0)[0] > 150
	assert sample_pixel(&frame, 1, 0) == [u8(0), 0, 0]!
	assert sample_pixel(&frame, 0, 1) == [u8(0), 0, 0]!
	assert sample_pixel(&frame, 1, 1) == [u8(0), 0, 0]!
	// A depth prepass must leave the solid rear surface visible through cutouts.
	scene.objects << v3d.Object{
		id:        9
		mesh:      v3d.Mesh{ triangles: cutout_quad(1.2) }
		transform: v3d.Transform{ position: v3d.vec3(0, 0, -1) }
		material:  v3d.Material{ color: v3d.color(1, 0, 0), unlit: true }
	}
	frame.render_with_options(&scene, camera, v3d.RenderOptions{})!
	ordinary := frame.rgb().clone()
	frame.render_with_options(&scene, camera, v3d.RenderOptions{ depth_prepass: true })!
	assert frame.rgb() == ordinary
	assert (frame.pick(1, 1) or { panic('missing rear surface') }).object_id == 9
}

fn test_opaque_textures_keep_every_texel() {
	mut frame := v3d.new_frame(2, 2)!
	camera := v3d.Camera{
		lens: v3d.Lens{
			near: 0.1
			far:  10
		}
	}
	frame.begin(camera, v3d.Color{})!
	rgb := []u8{len: 2 * 2 * 3, init: 255}
	texture := v3d.texture(2, 2, rgb)!
	mut scene := v3d.Scene{}
	scene.objects << v3d.Object{
		mesh:     v3d.Mesh{
			triangles: cutout_quad(0.577350269)
		}
		material: v3d.Material{
			texture:    texture
			unlit:      true
			alpha_test: 0.5
		}
	}
	frame.render_with_options(&scene, camera, v3d.RenderOptions{})!
	for y in 0 .. 2 {
		for x in 0 .. 2 {
			assert sample_pixel(&frame, x, y)[0] > 150
		}
	}
}

fn test_shadow_only_geometry_respects_texture_coverage() {
	mut frame := v3d.new_frame(33, 33)!
	receiver := v3d.Object{
		id:        1
		mesh:      v3d.Mesh{ triangles: cutout_quad(3) }
		transform: v3d.Transform{ position: v3d.vec3(0, 0, -3) }
	}
	mut scene := v3d.Scene{
		ambient: v3d.Color{}
		objects: [receiver]
		lights:  [v3d.Light{
			kind:     .point
			position: v3d.vec3(0, 0, -0.5)
			range:    12
		}]
	}
	options := v3d.RenderOptions{ shadows: true }
	rgb := [u8(255), 255, 255]
	scene.shadow_objects << v3d.Object{
		id:        2
		mesh:      v3d.Mesh{ triangles: cutout_quad(1) }
		transform: v3d.Transform{ position: v3d.vec3(0, 0, -1) }
		material:  v3d.Material{
			texture:    v3d.texture_alpha(1, 1, rgb, [u8(255)])!
			alpha_test: 0.5
		}
	}
	for offset in [-5, -3, 3, 5] {
		scene.shadow_objects << v3d.Object{
			mesh:      v3d.Mesh{ triangles: cutout_quad(0.5) }
			transform: v3d.Transform{ position: v3d.vec3(offset, 0, -1) }
		}
	}
	frame.render_with_options(&scene, v3d.Camera{}, options)!
	assert sample_pixel(&frame, 16, 16) == [u8(0), 0, 0]!
	assert (frame.pick(16, 16) or { panic('missing receiver') }).object_id == 1
	scene.shadow_objects[0].material = v3d.Material{
		texture:    v3d.texture_alpha(1, 1, rgb, [u8(0)])!
		alpha_test: 0.5
	}
	frame.render_with_options(&scene, v3d.Camera{}, options)!
	assert sample_pixel(&frame, 16, 16)[0] > 100
	scene.shadow_objects[0].material = v3d.Material{ no_shadow: true }
	frame.render_with_options(&scene, v3d.Camera{}, options)!
	assert sample_pixel(&frame, 16, 16)[0] > 100
}
