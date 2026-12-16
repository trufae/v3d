module v3d

// object_index searches the visible list, including edits made directly to objects.
pub fn (s &Scene) object_index(id u32) ?int {
	if id == 0 { return none }
	for i, obj in s.objects {
		if obj.id == id { return i }
	}
	return none
}

pub fn (s &Scene) object(id u32) ?Object {
	return s.objects[s.object_index(id)?]
}

// add_object keeps insertion order. Zero is reserved for unlabelled geometry.
pub fn (mut s Scene) add_object(obj Object) ! {
	if obj.id == 0 { return error('expected a nonzero object ID') }
	if _ := s.object_index(obj.id) { return error('duplicate object ID') }
	s.objects << obj
}

pub fn (mut s Scene) remove_object(id u32) ! {
	i := s.object_index(id) or { return error('unknown object ID') }
	s.objects.delete(i)
	s.parents.delete(id)
	for child, parent in s.parents.clone() {
		if parent == id { s.parents.delete(child) }
	}
}

pub fn (mut s Scene) set_transform(id u32, transform Transform) ! {
	i := s.object_index(id) or { return error('unknown object ID') }
	s.objects[i].transform = transform
}

pub fn (mut s Scene) set_material(id u32, material Material) ! {
	i := s.object_index(id) or { return error('unknown object ID') }
	material.validate()!
	s.objects[i].material = material
}

// clear resets objects, shadow casters, lights and environment to scene defaults.
pub fn (mut s Scene) clear() {
	s = Scene{}
}
