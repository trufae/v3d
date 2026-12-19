module main

import math
import v3d

fn center_rgb(frame &v3d.Frame) [3]u8 {
	rgb := frame.rgb()
	i := (frame.width * (frame.height / 2) + frame.width / 2) * 3
	return [rgb[i], rgb[i + 1], rgb[i + 2]]!
}

fn flat_mesh() v3d.Mesh {
	return v3d.Mesh{ triangles: [v3d.face(v3d.vec3(-2, -2, 0), v3d.vec3(2, -2, 0), v3d.vec3(0, 2, 0))] }
}

fn flat_object(id u32, z f32, material v3d.Material) v3d.Object {
	return v3d.Object{
		id:        id
		mesh:      flat_mesh()
		transform: v3d.Transform{ position: v3d.vec3(0, 0, z) }
		material:  material
	}
}

fn test_bilinear_material_filters_albedo_and_wraps() {
	tex := v3d.texture(2, 1, [u8(255), 0, 0, 0, 0, 255])!
	assert tex.sample_linear(0.25, 0.5).r == 1
	assert tex.sample_linear(0.5, 0.5).r == 0.5
	assert tex.sample_linear(0.5, 0.5).b == 0.5
	assert math.abs(tex.sample_linear(-0.001, 0.5).r - tex.sample_linear(0.999, 0.5).r) < 1e-6
	mut frame := v3d.new_frame(65, 65)!
	frame.begin(v3d.Camera{}, v3d.Color{})!
	triangle := v3d.Triangle{
		a: v3d.Vertex{ position: v3d.vec3(-2, -2, -3), u: 0.5 }
		b: v3d.Vertex{ position: v3d.vec3(2, -2, -3), u: 0.5 }
		c: v3d.Vertex{ position: v3d.vec3(0, 2, -3), u: 0.5 }
	}
	frame.draw_triangle(triangle, v3d.Material{ texture: tex, filter: .linear }, 1)
	frame.finish(v3d.PostProcess{})
	assert center_rgb(&frame) == [u8(147), 0, 147]!
	scene := v3d.Scene{
		objects: [v3d.Object{
			mesh:     v3d.Mesh{ triangles: [triangle] }
			material: v3d.Material{ texture: tex, filter: .linear, unlit: true }
		}]
	}
	frame.render_with_options(&scene, v3d.Camera{}, v3d.RenderOptions{ bilinear_textures: false })!
	assert center_rgb(&frame) == [u8(0), 0, 180]!
	frame.render_with_options(&scene, v3d.Camera{}, v3d.RenderOptions{})!
	assert center_rgb(&frame) == [u8(147), 0, 147]!
}

fn test_bump_perturbs_lighting_and_preserves_geometry() {
	heights := v3d.texture(4, 1, [u8(0), 0, 0, 85, 0, 0, 170, 0, 0, 255, 0, 0])!
	mut frame := v3d.new_frame(65, 65)!
	mut scene := v3d.Scene{
		ambient: v3d.Color{}
		lights:  [v3d.Light{ direction: v3d.vec3(-1, 0, 0) }]
		objects: [flat_object(7, -3, v3d.Material{})]
	}
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert center_rgb(&frame)[0] == 0
	flat := frame.pick(32, 32) or { panic('missing unbumped surface') }
	scene.objects[0].material = v3d.Material{ bump: v3d.BumpMap{ texture: heights, strength: 0.75 } }
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert center_rgb(&frame)[0] > 155
	bumped := frame.pick(32, 32) or { panic('missing bumped surface') }
	assert bumped == flat
	frame.render_with_options(&scene, v3d.Camera{}, v3d.RenderOptions{ bump_mapping: false })!
	assert center_rgb(&frame)[0] == 0
	assert (frame.pick(32, 32) or { panic('missing surface with bump mapping off') }) == flat
	scene.objects[0].material = v3d.Material{ bump: v3d.BumpMap{ texture: heights, strength: -0.75 } }
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert center_rgb(&frame)[0] == 0
}

fn test_scene_reflection_sees_nearest_object_outside_the_view() {
	mirror := flat_object(1, -5, v3d.Material{ reflection: v3d.Reflection{ strength: 1, mode: .scene } })
	far := flat_object(2, 3, v3d.Material{ color: v3d.color(0, 1, 0), unlit: true })
	near := flat_object(3, 2, v3d.Material{ color: v3d.color(1, 0, 0), unlit: true })
	blue := v3d.texture(1, 1, [u8(0), 0, 255])!
	mut scene := v3d.Scene{ objects: [far, near, mirror], environment: blue }
	mut frame := v3d.new_frame(65, 65)!
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert center_rgb(&frame) == [u8(180), 0, 0]!
	assert (frame.pick(32, 32) or { panic('missing mirror') }).object_id == 1
	scene.objects[1].transform.position = v3d.vec3(10, 0, 2)
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert center_rgb(&frame) == [u8(0), 180, 0]!
	scene.objects[0].transform.position = v3d.vec3(10, 0, 3)
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert center_rgb(&frame) == [u8(0), 0, 180]!
}

fn test_environment_reflection_clamps_latitude_at_the_pole() {
	tex := v3d.texture(1, 2, [u8(0), 255, 0, 0, 0, 255])!
	floor := v3d.face(v3d.vec3(-3, 0, -3), v3d.vec3(0, 0, 3), v3d.vec3(3, 0, -3))
	scene := v3d.Scene{
		environment: tex
		objects:     [v3d.Object{
			mesh:     v3d.Mesh{ triangles: [floor] }
			material: v3d.Material{ reflection: v3d.Reflection{ strength: 1 } }
		}]
	}
	mut frame := v3d.new_frame(65, 65)!
	camera := v3d.look_at(v3d.vec3(0, -3, 0), v3d.Vec3{}, v3d.Lens{})
	frame.render(&scene, camera, v3d.PostProcess{})!
	assert center_rgb(&frame) == [u8(0), 0, 180]!
}

fn test_planar_reflection_clips_behind_the_mirror_and_reuses_its_frame() {
	mirror := flat_object(1, -5, v3d.Material{ reflection: v3d.Reflection{ strength: 1, mode: .planar } })
	front := flat_object(2, 2, v3d.Material{ color: v3d.color(1, 0, 0), unlit: true })
	behind := flat_object(3, -7, v3d.Material{ color: v3d.color(0, 1, 0), unlit: true })
	mut scene := v3d.Scene{
		mirror:     v3d.MirrorPlane{ point: v3d.vec3(0, 0, -5), normal: v3d.vec3(0, 0, 1) }
		background: v3d.color(0, 0, 1)
		objects:    [front, behind, mirror]
	}
	mut frame := v3d.new_frame(65, 65)!
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert center_rgb(&frame) == [u8(180), 0, 0]!
	assert (frame.pick(32, 32) or { panic('missing planar mirror') }).object_id == 1
	frame.render_with_options(&scene, v3d.Camera{}, v3d.RenderOptions{ reflections: false })!
	assert center_rgb(&frame) == [u8(114), 114, 114]!
	assert (frame.pick(32, 32) or { panic('missing surface with reflections off') }).object_id == 1
	frame.render_with_options(&scene, v3d.Camera{}, v3d.RenderOptions{})!
	assert center_rgb(&frame) == [u8(180), 0, 0]!
	scene.objects[0].transform.position = v3d.vec3(8, 0, 2)
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert center_rgb(&frame) == [u8(0), 0, 180]!
	frame.resize(33, 33)!
	scene.objects[0].transform.position = v3d.vec3(0, 0, 2)
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert center_rgb(&frame) == [u8(180), 0, 0]!
}

fn test_tiled_mirror_reverses_culling_winding() ! {
	mirror := flat_object(1, -5, v3d.Material{reflection: v3d.Reflection{strength: 1, mode: .planar}})
	mut front := flat_object(2, 2, v3d.Material{color: v3d.color(1, 0, 0), unlit: true})
	front.transform.scale_xyz = v3d.vec3(-1, 1, 1)
	mut scene := v3d.Scene{
		mirror: v3d.MirrorPlane{point: v3d.vec3(0, 0, -5), normal: v3d.vec3(0, 0, 1)}
		background: v3d.color(0, 0, 1)
		objects: [front, mirror]
	}
	mut f := v3d.new_frame(65,65)!
	f.set_culling(true, true)
	f.set_workers(3)!
	f.render(&scene, v3d.Camera{}, v3d.RenderOptions{depth_prepass: true})!
	assert center_rgb(&f) == [u8(180), 0, 0]!
	scene.objects[0].transform.scale_xyz = v3d.vec3(1, 1, 1)
	f.render(&scene, v3d.Camera{}, v3d.RenderOptions{})!
	assert center_rgb(&f) == [u8(0), 0, 180]!
}

fn test_opaque_fog_skips_shading_but_preserves_coverage_and_picking() ! {
	mut frame := v3d.new_frame(65, 65)!
	frame.set_workers(3)!
	frame.enable_stats(true)
	hole := v3d.texture_alpha(1, 1, [u8(255), 255, 255], [u8(0)])!
	mirror := v3d.Material{ reflection: v3d.Reflection{ mode: .planar, strength: 1 } }
	mut scene := v3d.Scene{
		fog: v3d.Fog{ color: v3d.color(1, 0, 0), density: 1 }
		mirror: v3d.MirrorPlane{ point: v3d.vec3(0, 0, -6), normal: v3d.vec3(0, 0, 1) }
		objects: [
			flat_object(1, -6, mirror),
			flat_object(2, -5, v3d.Material{ texture: hole, alpha_test: 0.5 }),
			flat_object(3, 2, v3d.Material{ color: v3d.color(0, 1, 0), unlit: true }),
		]
	}
	options := v3d.RenderOptions{ depth_prepass: true, track_triangles: true }
	frame.render(&scene, v3d.Camera{}, options)!
	assert frame.render_stats().shaded_pixels == 0
	assert center_rgb(&frame) == [u8(180), 0, 0]!
	assert frame.pick(32, 32)?.object_id == 1
	assert frame.triangle_at(32, 32)? == 0
	frame.render(&scene, v3d.Camera{}, v3d.RenderOptions{ ...options, fog: false })!
	assert center_rgb(&frame) == [u8(0), 180, 0]!
	assert frame.render_stats().shaded_pixels > 0
	scene.objects = [flat_object(4, -5, v3d.Material{ opacity: 0.5 })]
	frame.render(&scene, v3d.Camera{}, v3d.RenderOptions{})!
	assert center_rgb(&frame) == [u8(147), 0, 0]!
	assert frame.pick(32, 32) == none
	assert frame.render_stats().shaded_pixels == 0
}

fn test_nearly_opaque_fog_keeps_bright_highlights() ! {
	mut frame := v3d.new_frame(65, 65)!
	scene := v3d.Scene{
		fog: v3d.Fog{ density: 1 }
		objects: [flat_object(1, -4.16, v3d.Material{ color: v3d.color(1e7, 0, 0), unlit: true })]
	}
	frame.render(&scene, v3d.Camera{}, v3d.RenderOptions{})!
	assert center_rgb(&frame)[0] > 0
}

fn test_fog_can_hide_a_reflected_hit_without_hiding_the_mirror() ! {
	mut frame := v3d.new_frame(65, 65)!
	mirror := v3d.Material{ reflection: v3d.Reflection{ mode: .scene, strength: 1 } }
	hidden := v3d.Material{ shader: fn (fragment v3d.Fragment, base v3d.Color) v3d.Color {
		panic('shaded a reflected surface behind opaque fog')
	} }
	scene := v3d.Scene{
		fog: v3d.Fog{ density: 1, color: v3d.color(0, 1, 0) }
		objects: [flat_object(1, -1, mirror), flat_object(2, 4, hidden)]
	}
	frame.render(&scene, v3d.Camera{}, v3d.RenderOptions{})!
	assert center_rgb(&frame) == [u8(0), 180, 0]!
}

fn test_soft_fog_fades_and_stops_at_opaque_geometry() {
	mut scene := v3d.Scene{
		fog_volumes: [v3d.FogVolume{ position: v3d.vec3(0, 0, -4), density: 1 }]
	}
	mut frame := v3d.new_frame(65, 65)!
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	uniform := center_rgb(&frame)
	scene.fog_volumes[0] = v3d.FogVolume{ ...scene.fog_volumes[0], soft_edges: true }
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	soft := center_rgb(&frame)
	assert soft[0] > 0 && soft[0] < uniform[0]
	assert frame.rgb()[(32 * frame.width + 43) * 3] < soft[0]
	scene.objects = [flat_object(1, -3, v3d.Material{ color: v3d.Color{}, unlit: true })]
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert center_rgb(&frame) == [u8(0), 0, 0]!
}

fn test_animation_samples_absolute_time_and_moves_colliders() {
	start := v3d.Transform{ position: v3d.vec3(-4, 0, -5) }
	middle := v3d.Transform{ position: v3d.vec3(0, 0, -5), rotation: v3d.vec3(0, f32(math.pi), 0), scale: 2 }
	keys := [v3d.Keyframe{ time: 0, transform: start }, v3d.Keyframe{ time: 2, transform: middle },
		v3d.Keyframe{ time: 4, transform: start }]
	loop := v3d.animation(keys, true)!
	once := v3d.animation(keys[..2], false)!
	assert loop.duration() == 4
	assert loop.sample(5).position.x == -2 && loop.sample(-3).scale == 1.5
	assert math.abs(loop.sample(1).rotation.y - f32(math.pi / 2)) < 1e-6
	assert loop.sample(4).position.x == start.position.x
	assert once.sample(-1) == start && once.sample(7) == middle
	if _ := v3d.animation([keys[0], keys[0]], false) {
		panic('accepted duplicate keyframe time')
	}
	mesh := v3d.box(v3d.vec3(1, 1, 1))
	mut scene := v3d.Scene{
		objects: [v3d.Object{
			id:        15
			mesh:      mesh
			collider:  mesh.bounds()
			transform: start
			animation: once
		}]
	}
	origin, delta := v3d.Vec3{}, v3d.vec3(0, 0, -10)
	assert scene.sweep(origin, delta, origin) == none
	scene.animate(2)
	hit := scene.sweep(origin, delta, origin) or { panic('animated collider did not move') }
	assert hit.object_id == 15 && math.abs(hit.fraction - 0.4) < 1e-6
	mut frame := v3d.new_frame(65, 65)!
	frame.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert (frame.pick(32, 32) or { panic('animated mesh did not move') }).object_id == 15
}

fn test_unlit_planar_mirror_sees_scene_reflections_with_shadows_off() {
	mirror := flat_object(1, -5, v3d.Material{
		color: v3d.color(1, 0, 0)
		unlit: true
		reflection: v3d.Reflection{ strength: 1, mode: .planar }
	})
	front := flat_object(2, 2, v3d.Material{ reflection: v3d.Reflection{ strength: 1, mode: .scene } })
	scene := v3d.Scene{
		mirror: v3d.MirrorPlane{ point: v3d.vec3(0, 0, -5), normal: v3d.vec3(0, 0, 1) }
		background: v3d.color(0, 0, 1)
		objects: [front, mirror]
	}
	mut frame := v3d.new_frame(65, 65)!
	for shadows in [false, true] {
		frame.render_with_options(&scene, v3d.Camera{}, v3d.RenderOptions{ shadows: shadows })!
		assert center_rgb(&frame) == [u8(180), 0, 0]!
	}
}

fn test_blending_sorts_after_opaque_without_writing_depth() ! {
	near := flat_object(1, -2, v3d.Material{unlit: true, color: v3d.color(1, 0, 0), opacity: 0.5})
	far := flat_object(2, -3, v3d.Material{unlit: true, color: v3d.color(0, 1, 0), opacity: 0.5})
	back := flat_object(3, -4, v3d.Material{unlit: true, color: v3d.color(0, 0, 1)})
	mut scene := v3d.Scene{objects: [near, back, far]}
	mut f := v3d.new_frame(65, 65)!
	for prepass in [false, true] {
		f.render_with_options(&scene, v3d.Camera{}, v3d.RenderOptions{depth_prepass: prepass})!
		f.finish_linear(v3d.Grade{})
		assert center_rgb(&f) == [u8(128), 64, 64]!
		assert f.pick(32, 32)?.object_id == 3
	}
	scene.objects[0].material = v3d.Material{...near.material, blend_write_depth: true}
	f.render(&scene, v3d.Camera{}, v3d.PostProcess{})!
	assert f.pick(32, 32)?.object_id == 1
}

fn test_blended_quad_shared_edge_is_drawn_once() ! {
	mut f := v3d.new_frame(65, 65)!
	f.begin(v3d.Camera{}, v3d.Color{})!
	for t in v3d.quad(v3d.vec3(-1, 1, -2), v3d.vec3(1, 1, -2), v3d.vec3(1, -1, -2), v3d.vec3(-1, -1, -2)) {
		f.draw_triangle(t, v3d.Material{opacity: 0.5}, 1)
	}
	f.finish_linear(v3d.Grade{})
	assert center_rgb(&f) == [u8(128), 128, 128]!
}

fn test_animated_shadow_only_caster_moves_and_rewinds() ! {
	clip := v3d.animation([
		v3d.Keyframe{ time: 0, transform: v3d.Transform{ position: v3d.vec3(0, 0, -2) } },
		v3d.Keyframe{ time: 1, transform: v3d.Transform{ position: v3d.vec3(6, 0, -2) } },
	], false)!
	mut scene := v3d.Scene{
		objects:        [flat_object(1, -4, v3d.Material{})]
		shadow_objects: [v3d.Object{ mesh: flat_mesh(), animation: clip }]
		lights:         [v3d.Light{ direction: v3d.vec3(0, 0, 1) }]
		ambient:        v3d.Color{}
	}
	mut frame := v3d.new_frame(33, 33)!
	for time in [0.0, 1.0, 0.0] {
		scene.animate(time)
		frame.render_with_options(&scene, v3d.Camera{}, v3d.RenderOptions{ shadows: true })!
		assert center_rgb(&frame)[0] == if time == 0 { 0 } else { 180 }
		assert frame.pick(16, 16)?.object_id == 1
	}
}

fn test_mirror_prepass_skips_hidden_pixels_and_keeps_transparent_reflections() ! {
	reflector := v3d.Material{reflection: v3d.Reflection{strength: 1, mode: .planar}}
	mut mirror := flat_object(1, -5, reflector)
	mirror.transform.scale = 0.35
	mut source := flat_object(2, 2, v3d.Material{unlit: true, color: v3d.color(1, 0, 0)})
	source.transform.scale = 4
	cover := flat_object(3, -3, v3d.Material{unlit: true, color: v3d.color(0, 0, 1)})
	mut scene := v3d.Scene{
		mirror: v3d.MirrorPlane{point: v3d.vec3(0, 0, -5), normal: v3d.vec3(0, 0, 1)}
		objects: [source, mirror, cover]
	}
	mut f := v3d.new_frame(99, 67)!
	f.enable_stats(true)
	for workers in [1, 4] {
		f.set_workers(workers)!
		for opacity in [f32(1), f32(0.5)] {
			scene.objects[1].material = v3d.Material{...reflector, opacity: opacity}
			for x in [f32(10), 0.6, 0] {
				scene.objects[2].transform.position = v3d.vec3(x, 0, -3)
				f.render(&scene, v3d.Camera{}, v3d.RenderOptions{})!
				expected := f.rgb().clone()
				full := f.render_stats().shaded_pixels
				f.render(&scene, v3d.Camera{}, v3d.RenderOptions{depth_prepass: true})!
				assert f.rgb() == expected
				if opacity == 1 { assert f.render_stats().shaded_pixels < full }
			}
		}
	}
}
