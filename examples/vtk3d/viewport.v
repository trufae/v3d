module main

import math
import v3d

const orbit_pitch_limit = f32(1.48)

fn (mut e Editor) render_view(width int, height int) ! {
	if !e.frame_dirty && e.frame.width == width && e.frame.height == height {
		return
	}
	e.frame.resize(width, height)!
	camera := e.project.orbit.camera()
	settings := e.project.render
	scene := e.project.render_scene(e.textures)
	options := v3d.RenderOptions{
		reflections:       false
		bump_mapping:      false
		bilinear_textures: settings.linear
		fog:               settings.fog
		shadows:           settings.shadows && !settings.unlit
		track_triangles:   e.component_mode != .object
		post_process:      v3d.PostProcess{ exposure: settings.exposure, bloom: settings.bloom }
	}
	if settings.grid || settings.light_guides {
		e.frame.render_with_options(&scene, camera, v3d.RenderOptions{ ...options, post_process: v3d.PostProcess{} })!
		if settings.grid {
			e.draw_grid()
		}
		if settings.light_guides {
			e.draw_light_guides(camera)
		}
		e.frame.finish(options.post_process)
	} else {
		e.frame.render_with_options(&scene, camera, options)!
	}
	e.frame_dirty = false
}

fn (mut e Editor) draw_grid() {
	view := e.project.orbit
	base := f32(math.pow(10, math.floor(math.log10(view.distance / 8))))
	ratio := view.distance / (8 * base)
	step := base * if ratio >= 5 {
		f32(5)
	} else if ratio >= 2 {
		f32(2)
	} else {
		f32(1)
	}
	x0 := f32(math.round(view.target.x / step))
	z0 := f32(math.round(view.target.z / step))
	span := 24
	for i in -span .. span + 1 {
		x, z := (x0 + i) * step, (z0 + i) * step
		major := v3d.color(0.041, 0.049, 0.065)
		minor := v3d.color(0.023, 0.028, 0.037)
		x_color := if z == 0 {
			v3d.color(0.15, 0.044, 0.05)
		} else if math.fmod(z0 + i, 5) == 0 {
			major
		} else {
			minor
		}
		z_color := if x == 0 {
			v3d.color(0.046, 0.073, 0.19)
		} else if math.fmod(x0 + i, 5) == 0 {
			major
		} else {
			minor
		}
		e.frame.draw_line(v3d.vec3((x0 - span) * step, 0, z), v3d.vec3((x0 + span) * step, 0, z), 1,
			v3d.Stroke{ color: x_color })
		e.frame.draw_line(v3d.vec3(x, 0, (z0 - span) * step), v3d.vec3(x, 0, (z0 + span) * step), 1,
			v3d.Stroke{ color: z_color })
	}
}

fn (mut e Editor) draw_light_guides(camera v3d.Camera) {
	for item in e.project.entities {
		if item.kind !in [.light, .fog_point] || !e.project.visible(item) {
			continue
		}
		p := e.project.world_position(item)
		center := e.frame.project(p) or { continue }
		radius := center.depth * 3 / e.frame.height
		dx, dy := camera.right().scale(radius), camera.up().scale(radius)
		shape := [p + dy, p + dx, p - dy, p - dx]!
		color := if item.kind == .light {
			v3d.color(0.69, 0.50, 0.15)
		} else {
			v3d.color(0.26, 0.54, 0.72)
		}
		stroke := v3d.Stroke{ color: color, object_id: item.id }
		for i in 0 .. shape.len {
			e.frame.draw_line(shape[i], shape[(i + 1) % shape.len], 1, stroke)
		}
		e.frame.draw_line(p - dx, p + dx, 1, stroke)
	}
}

fn (e &Editor) pick_id(x int, y int) u32 {
	hit := e.frame.pick(x, y) or { return 0 }
	return hit.object_id
}
