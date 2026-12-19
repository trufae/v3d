module main

import v3d

fn test_point_light_ignores_backfaces_and_blockers_past_the_light() ! {
	mut f := v3d.new_frame(33, 33)!
	face := v3d.face(v3d.vec3(-2, -2, -3), v3d.vec3(2, -2, -3), v3d.vec3(0, 2, -3))
	light := v3d.Light{ kind: .point, position: v3d.vec3(0, 0, -1), range: 4 }
	mut scene := v3d.Scene{
		objects: [v3d.Object{
			mesh: v3d.Mesh{ triangles: [face] }
			material: v3d.Material{ specular: 1 }
		}]
		shadow_objects: [v3d.Object{ mesh: v3d.box(v3d.vec3(0.5, 0.5, 0.5)) }]
		lights: [light]
		ambient: v3d.Color{}
	}
	options := v3d.RenderOptions{ shadows: true }
	f.render(&scene, v3d.Camera{}, options)!
	f.finish_linear(v3d.Grade{})
	center := 3 * (16 * 33 + 16)
	assert f.rgb()[center] == 128
	for z in [f32(-3), -4, 1] {
		scene.lights[0] = v3d.Light{ ...light, position: v3d.vec3(0, 0, z) }
		f.render(&scene, v3d.Camera{}, options)!
		assert f.rgb()[center] == 0
	}
}

fn test_spotlight_attenuation_and_specular() ! {
	light := v3d.Light{ kind: .spot, direction: v3d.vec3(0, 0, -1), range: 4, inner_angle: 0.1, outer_angle: 0.3 }
	light.validate()!
	t := v3d.face(v3d.vec3(-4, -2, -2), v3d.vec3(4, -2, -2), v3d.vec3(0, 3, -2))
	mut s := v3d.Scene{ ambient: v3d.Color{}, lights: [light], objects: [v3d.Object{ mesh: v3d.Mesh{ triangles: [t] } }] }
	mut f := v3d.new_frame(65, 65)!
	c := v3d.Camera{}
	o := v3d.RenderOptions{ shadows: true }
	f.render(&s, c, o)!
	f.finish_linear(v3d.Grade{})
	at := 3 * (32 * 65 + 32)
	assert f.rgb()[at] == 64 && f.rgb()[at + 60] == 0
	s.lights[0] = v3d.Light{ ...light, attenuation: 1 }
	f.render(&s, c, o)!
	f.finish_linear(v3d.Grade{})
	assert f.rgb()[at] == 128
	s.objects[0].material = v3d.Material{ color: v3d.Color{}, specular: 1, roughness: 0.05 }
	f.render(&s, c, o)!
	f.finish_linear(v3d.Grade{})
	assert f.rgb()[at] == 128
	sharp := f.rgb()[at + 18]
	s.objects[0].material = v3d.Material{ color: v3d.Color{}, specular: 1, roughness: 1 }
	f.render(&s, c, o)!
	f.finish_linear(v3d.Grade{})
	assert f.rgb()[at + 18] > sharp
	s.shadow_objects = [v3d.Object{ mesh: v3d.box(v3d.vec3(0.5, 0.5, 0.5)), transform: v3d.Transform{ position: v3d.vec3(0, 0, -1) } }]
	f.render(&s, c, o)!
	f.finish_linear(v3d.Grade{})
	assert f.rgb()[at] == 0
}
