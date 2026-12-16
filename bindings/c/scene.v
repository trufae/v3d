module v3d_c

import v3d

struct CScene {
mut:
	data v3d.Scene
	indices map[u32]int
}

fn (mut scene CScene) add(obj v3d.Object) {
	scene.indices[obj.id] = scene.data.objects.len
	scene.data.objects << obj
}

@[export: 'v3d_scene_new']
fn scene_new() &CScene {
	scene := &CScene{}
	mut ctx := current_context()
	ctx.scenes[uint(scene)] = scene
	return scene
}

@[export: 'v3d_scene_free']
fn scene_free(scene &CScene) {
	if isnil(scene) || !owns_scene(scene) { return }
	mut ctx := current_context()
	ctx.scenes.delete(uint(scene))
}

@[export: 'v3d_scene_clear']
fn scene_clear(mut scene CScene) {
	if !owns_scene(scene) { return }
	scene = CScene{}
}

@[export: 'v3d_scene_set_background']
fn set_background(mut scene CScene, color v3d.Color) {
	if !owns_scene(scene) { return }
	scene.data.background = color
}

@[export: 'v3d_scene_set_ambient']
fn set_ambient(mut scene CScene, color v3d.Color) {
	if !owns_scene(scene) { return }
	scene.data.ambient = color
}

@[export: 'v3d_scene_set_fog']
fn set_fog(mut scene CScene, color v3d.Color, density f32) {
	if !owns_scene(scene) { return }
	scene.data.fog = v3d.Fog{ color: color, density: density }
}

@[export: 'v3d_scene_clear_lights']
fn clear_lights(mut scene CScene) {
	if !owns_scene(scene) { return }
	scene.data.lights.clear()
}

@[export: 'v3d_scene_add_directional_light']
fn add_directional_light(mut scene CScene, direction v3d.Vec3, color v3d.Color, intensity f32) {
	if !owns_scene(scene) { return }
	scene.data.lights << v3d.Light{ direction: direction, color: color, intensity: intensity }
}

@[export: 'v3d_scene_add_point_light']
fn add_point_light(mut scene CScene, position v3d.Vec3, color v3d.Color, intensity f32, radius f32) {
	if !owns_scene(scene) { return }
	scene.data.lights << v3d.Light{ kind: .point, position: position, color: color, intensity: intensity, range: radius }
}

fn object_index(scene &CScene, id u32) ?int {
	if !owns_scene(scene) { return none }
	return scene.indices[id] or {
		fail(.not_found, 'unknown object ID')
		return none
	}
}

fn can_add(scene &CScene, id u32) bool {
	if !owns_scene(scene) { return false }
	if id == 0 { return fail(.invalid_argument, 'missing scene or zero ID') }
	if id in scene.indices { return fail(.duplicate_id, 'duplicate object ID') }
	return true
}

@[export: 'v3d_scene_add_box']
fn add_box(mut scene CScene, id u32, size v3d.Vec3, color v3d.Color) bool {
	if !can_add(scene, id) { return false }
	scene.add(v3d.Object{ id: id, mesh: v3d.box(size), material: v3d.Material{ color: color } })
	return true
}

@[export: 'v3d_scene_add_mesh']
fn add_mesh(mut scene CScene, id u32, triangles &v3d.Triangle, count uint, color v3d.Color) bool {
	if !can_add(scene, id) { return false }
	mesh := copy_mesh(triangles, count) or { return fail(.invalid_argument, err.msg()) }
	scene.add(v3d.Object{ id: id, mesh: mesh, material: v3d.Material{ color: color } })
	return true
}

@[export: 'v3d_scene_remove']
fn remove_object(mut scene CScene, id u32) bool {
	i := object_index(scene, id) or { return false }
	scene.data.remove_object(id) or { return fail(.not_found, err.msg()) }
	scene.indices.delete(id)
	// Preserve insertion order for equal-depth surfaces.
	for j in i .. scene.data.objects.len {
		scene.indices[scene.data.objects[j].id] = j
	}
	return true
}

@[export: 'v3d_scene_set_transform']
fn set_transform(mut scene CScene, id u32, position v3d.Vec3, rotation v3d.Vec3, scale v3d.Vec3) bool {
	i := object_index(scene, id) or { return false }
	scene.data.objects[i].transform = v3d.transform_xyz(position, rotation, scale)
	return true
}

@[export: 'v3d_scene_set_material']
fn set_material(mut scene CScene, id u32, color v3d.Color, unlit bool, reflection f32) bool {
	i := object_index(scene, id) or { return false }
	scene.data.objects[i].material = v3d.Material{
		...scene.data.objects[i].material
		color:      color
		unlit:      unlit
		reflection: v3d.Reflection{ mode: .scene, strength: reflection }
	}
	return true
}

@[export: 'v3d_scene_set_texture']
fn set_texture(mut scene CScene, id u32, width i32, height i32, rgb &u8, length uint, bilinear bool) bool {
	i := object_index(scene, id) or { return false }
	texture := copy_texture(width, height, rgb, length) or { return fail(.invalid_argument, err.msg()) }
	scene.data.objects[i].material = v3d.Material{
		...scene.data.objects[i].material
		texture: texture
		filter:  if bilinear { v3d.TextureFilter.linear } else { .nearest }
	}
	return true
}

@[export: 'v3d_scene_clear_texture']
fn clear_texture(mut scene CScene, id u32) bool {
	i := object_index(scene, id) or { return false }
	scene.data.objects[i].material = v3d.Material{
		...scene.data.objects[i].material
		texture: v3d.Texture{}
	}
	return true
}

struct CTransformUpdate {
	id u32
	position v3d.Vec3
	rotation v3d.Vec3
	scale v3d.Vec3
}

@[export: 'v3d_scene_set_transforms']
fn set_transforms(mut scene CScene, updates &CTransformUpdate, count uint) bool {
	if !owns_scene(scene) { return false }
	if (count > 0 && isnil(updates)) || count > uint(max_i32) / sizeof(CTransformUpdate) {
		return fail(.invalid_argument, 'invalid transform batch')
	}
	for i in 0 .. int(count) {
		object_index(scene, unsafe { updates[i].id }) or { return false }
	}
	for i in 0 .. int(count) {
		u := unsafe { updates[i] }
		scene.data.objects[scene.indices[u.id]].transform = v3d.transform_xyz(u.position, u.rotation, u.scale)
	}
	return true
}

@[export: 'v3d_scene_object_count']
fn object_count(scene &CScene) uint {
	if !owns_scene(scene) { return 0 }
	return uint(scene.data.objects.len)
}

@[export: 'v3d_scene_object_id']
fn object_id(scene &CScene, index uint) u32 {
	if !owns_scene(scene) { return 0 }
	if index >= uint(scene.data.objects.len) {
		fail(.invalid_argument, 'invalid object index')
		return 0
	}
	return scene.data.objects[int(index)].id
}

@[export: 'v3d_scene_has_object']
fn has_object(scene &CScene, id u32) bool {
	if !owns_scene(scene) { return false }
	return id in scene.indices
}

@[export: 'v3d_scene_set_scale']
fn set_scale(mut scene CScene, id u32, scale v3d.Vec3) bool {
	i := object_index(scene, id) or { return false }
	if !finite_vec(scale) { return fail(.invalid_argument, 'expected finite scale') }
	scene.data.objects[i].transform.set_scale(scale)
	return true
}

@[export: 'v3d_scene_set_uniform_scale']
fn set_uniform_scale(mut scene CScene, id u32, scale f32) bool {
	return set_scale(mut scene, id, v3d.vec3(scale, scale, scale))
}

@[export: 'v3d_scene_get_transform']
fn get_transform(scene &CScene, id u32, mut out CTransformUpdate) bool {
	if isnil(&out) { return fail(.invalid_argument, 'missing transform output') }
	i := object_index(scene, id) or { return false }
	t := scene.data.objects[i].transform
	out = CTransformUpdate{id, t.position, t.rotation, t.effective_scale()}
	return true
}
