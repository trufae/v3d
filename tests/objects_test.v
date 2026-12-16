module main

import v3d

fn test_scene_object_lifecycle() ! {
	mut scene := v3d.Scene{objects: [v3d.Object{id: 7}]}
	scene.add_object(v3d.Object{id: 4})!
	scene.add_object(v3d.Object{id: 3})!
	mut rejected := 0
	scene.add_object(v3d.Object{id: 4}) or { rejected++ }
	scene.add_object(v3d.Object{}) or { rejected++ }
	scene.remove_object(99) or { rejected++ }
	assert rejected == 3 && scene.objects.len == 3
	scene.remove_object(4)!
	assert scene.object_index(3)? == 1
	scene.objects.reverse_in_place()
	assert scene.object_index(3)? == 0
	scene.set_transform(3, v3d.Transform{scale: 2})!
	scene.set_material(3, v3d.Material{unlit: true})!
	obj := scene.object(3)?
	assert obj.transform.scale == 2 && obj.material.unlit
	scene.clear()
	assert scene.object(3) == none && scene.objects.len == 0
	scene.add_object(obj)!
}

fn test_material_defaults_and_validation() ! {
	m := v3d.Material{}
	m.validate()!
	assert m.color == v3d.color(1, 1, 1) && m.opacity == 1 && !m.unlit
	mut scene := v3d.Scene{}
	scene.add_object(v3d.Object{id: 1})!
	scene.set_material(1, v3d.Material{opacity: 2}) or {
		assert scene.object(1)?.material.opacity == 1
		return
	}
	assert false
}

fn test_scale_replacement_and_mixed_keyframes() ! {
	mut t := v3d.Transform{scale: 2, scale_xyz: v3d.vec3(3, 1, 2)}
	assert t.effective_scale() == v3d.vec3(6, 2, 4)
	t.set_uniform_scale(2)
	assert t.effective_scale() == v3d.vec3(2, 2, 2)
	mut end := t
	end.set_scale(v3d.vec3(-2, 4, 6))
	assert end.point(v3d.vec3(1, 1, 1)) == v3d.vec3(-2, 4, 6)
	clip := v3d.animation([v3d.Keyframe{transform: t}, v3d.Keyframe{time: 1, transform: end}], false)!
	assert clip.sample(0.5).effective_scale() == v3d.vec3(0, 3, 4)
}
