module v3d_c

import v3d

@[export:'v3d_scene_add_group']
fn add_group(mut s CScene, id u32) bool {
	if !can_add(s, id) { return false }
	s.add(v3d.Object{ id: id })
	return true
}

@[export:'v3d_scene_set_parent']
fn set_parent(mut s CScene, id u32, parent u32) bool {
	object_index(s, id) or { return false }
	if parent != 0 { object_index(s, parent) or { return false } }
	s.data.set_parent(id, parent) or { return fail(.invalid_argument, err.msg()) }
	return true
}

@[export:'v3d_scene_get_parent']
fn get_parent(s &CScene, id u32, out &u32) bool {
	object_index(s, id) or { return false }
	if isnil(out) { return fail(.invalid_argument, 'missing parent output') }
	parent := s.data.parent(id) or { return false }
	unsafe { *out = parent }
	return true
}

@[export:'v3d_scene_local_to_world']
fn local_to_world(s &CScene, id u32, p v3d.Vec3, mut out v3d.Vec3) bool {
	object_index(s, id) or { return false }
	if isnil(&out) { return fail(.invalid_argument, 'missing point output') }
	out = s.data.local_to_world(id, p) or { return fail(.invalid_argument, err.msg()) }
	return true
}

@[export:'v3d_scene_world_to_local']
fn world_to_local(s &CScene, id u32, p v3d.Vec3, mut out v3d.Vec3) bool {
	object_index(s, id) or { return false }
	if isnil(&out) { return fail(.invalid_argument, 'missing point output') }
	out = s.data.world_to_local(id, p) or { return fail(.invalid_argument, err.msg()) }
	return true
}
