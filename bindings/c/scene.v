module v3d_c

import v3d

@[export: 'v3d_scene_new']
fn scene_new() &v3d.Scene {
	scene := &v3d.Scene{}
	c_scenes[uint(scene)] = scene
	return scene
}

@[export: 'v3d_scene_free']
fn scene_free(scene &v3d.Scene) {
	c_scenes.delete(uint(scene))
}

@[export: 'v3d_scene_clear']
fn scene_clear(mut scene v3d.Scene) {
	scene = v3d.Scene{}
}

@[export: 'v3d_scene_set_background']
fn set_background(mut scene v3d.Scene, color v3d.Color) {
	scene.background = color
}

@[export: 'v3d_scene_set_ambient']
fn set_ambient(mut scene v3d.Scene, color v3d.Color) {
	scene.ambient = color
}

@[export: 'v3d_scene_set_fog']
fn set_fog(mut scene v3d.Scene, color v3d.Color, density f32) {
	scene.fog = v3d.Fog{ color: color, density: density }
}

@[export: 'v3d_scene_clear_lights']
fn clear_lights(mut scene v3d.Scene) {
	scene.lights.clear()
}

@[export: 'v3d_scene_add_directional_light']
fn add_directional_light(mut scene v3d.Scene, direction v3d.Vec3, color v3d.Color, intensity f32) {
	scene.lights << v3d.Light{ direction: direction, color: color, intensity: intensity }
}

@[export: 'v3d_scene_add_point_light']
fn add_point_light(mut scene v3d.Scene, position v3d.Vec3, color v3d.Color, intensity f32, radius f32) {
	scene.lights << v3d.Light{ kind: .point, position: position, color: color, intensity: intensity, range: radius }
}

fn object_index(scene &v3d.Scene, id u32) ?int {
	if isnil(scene) {
		fail(.invalid_argument, 'missing scene')
		return none
	}
	for i, object in scene.objects {
		if object.id == id { return i }
	}
	fail(.not_found, 'unknown object ID')
	return none
}

fn can_add(scene &v3d.Scene, id u32) bool {
	if isnil(scene) || id == 0 { return fail(.invalid_argument, 'missing scene or zero ID') }
	if scene.objects.any(it.id == id) { return fail(.duplicate_id, 'duplicate object ID') }
	return true
}

@[export: 'v3d_scene_add_box']
fn add_box(mut scene v3d.Scene, id u32, size v3d.Vec3, color v3d.Color) bool {
	if !can_add(scene, id) { return false }
	scene.objects << v3d.Object{ id: id, mesh: v3d.box(size), material: v3d.Material{ color: color } }
	return true
}

@[export: 'v3d_scene_add_mesh']
fn add_mesh(mut scene v3d.Scene, id u32, triangles &v3d.Triangle, count uint, color v3d.Color) bool {
	if !can_add(scene, id) { return false }
	if isnil(triangles) || count == 0
		|| count > uint(max_i32) / sizeof(v3d.Triangle) {
		return fail(.invalid_argument, 'invalid triangle buffer')
	}
	mesh := v3d.Mesh{ triangles: []v3d.Triangle{len: int(count), init: unsafe { triangles[index] }} }
	scene.objects << v3d.Object{ id: id, mesh: mesh, material: v3d.Material{ color: color } }
	return true
}

@[export: 'v3d_scene_remove']
fn remove_object(mut scene v3d.Scene, id u32) bool {
	i := object_index(scene, id) or { return false }
	scene.objects.delete(i)
	return true
}

@[export: 'v3d_scene_set_transform']
fn set_transform(mut scene v3d.Scene, id u32, position v3d.Vec3, rotation v3d.Vec3, scale v3d.Vec3) bool {
	i := object_index(scene, id) or { return false }
	scene.objects[i].transform = v3d.Transform{ position: position, rotation: rotation, scale_xyz: scale }
	return true
}

@[export: 'v3d_scene_set_material']
fn set_material(mut scene v3d.Scene, id u32, color v3d.Color, unlit bool, reflection f32) bool {
	i := object_index(scene, id) or { return false }
	scene.objects[i].material = v3d.Material{
		...scene.objects[i].material
		color:      color
		unlit:      unlit
		reflection: v3d.Reflection{ mode: .scene, strength: reflection }
	}
	return true
}

@[export: 'v3d_scene_set_texture']
fn set_texture(mut scene v3d.Scene, id u32, width i32, height i32, rgb &u8, length uint, bilinear bool) bool {
	if isnil(rgb) || length > max_i32 { return fail(.invalid_argument, 'invalid texture data') }
	i := object_index(scene, id) or { return false }
	data := unsafe { rgb.vbytes(int(length)) }
	texture := v3d.texture(width, height, data) or { return fail(.invalid_argument, err.msg()) }
	scene.objects[i].material = v3d.Material{
		...scene.objects[i].material
		texture: texture
		filter:  if bilinear { v3d.TextureFilter.linear } else { .nearest }
	}
	return true
}

@[export: 'v3d_scene_clear_texture']
fn clear_texture(mut scene v3d.Scene, id u32) bool {
	i := object_index(scene, id) or { return false }
	scene.objects[i].material = v3d.Material{
		...scene.objects[i].material
		texture: v3d.Texture{}
	}
	return true
}
