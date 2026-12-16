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
