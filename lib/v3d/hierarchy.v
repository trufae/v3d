module v3d

// A group is an empty object and shares the scene ID namespace.
pub fn (mut s Scene) add_group(id u32) ! {
	s.add_object(Object{ id: id })!
}

pub fn (s &Scene) parent(id u32) ?u32 {
	s.object_index(id)?
	return s.parents[id]
}

// Reparenting preserves local transforms. Zero detaches the child.
pub fn (mut s Scene) set_parent(id u32, parent u32) ! {
	s.object_index(id) or { return error('unknown child') }
	if parent == 0 {
		s.parents.delete(id)
		return
	}
	s.object_index(parent) or { return error('unknown parent') }
	mut p := parent
	for p != 0 {
		if p == id { return error('cyclic hierarchy') }
		p = s.parents[p]
	}
	s.parents[id] = parent
}

fn (o &Object) pose() Pose {
	if o.world.composed { return o.world }
	return o.transform.pose()
}

// Compose full affine bases. A rotated child under nonuniform scale can
// contain shear. Normals follow the inverse transpose of the linear part.
fn (p Pose) compose(child Pose) Pose {
	x := p.direction(child.direction(vec3(1, 0, 0)))
	y := p.direction(child.direction(vec3(0, 1, 0)))
	z := p.direction(child.direction(vec3(0, 0, 1)))
	det := x.dot(y.cross(z))
	inv := if det == 0 { f32(0) } else { 1 / det }
	return Pose{
		composed: true
		origin:   p.origin + p.direction(child.origin)
		x:        x
		y:        y
		z:        z
		scale:    vec3(1, 1, 1)
		nx:       y.cross(z).scale(inv)
		ny:       z.cross(x).scale(inv)
		nz:       x.cross(y).scale(inv)
	}
}

// Resolve each chain once without recursion. Keep the source transforms local
// so grouping, animation and edits never accumulate world-space rounding.
fn (s &Scene) world_scene() !Scene {
	mut objects := s.objects.clone()
	mut indices := map[u32]int{}
	for i, obj in objects {
		if obj.id == 0 { continue }
		if obj.id in indices { return error('ambiguous object ID in hierarchy') }
		indices[obj.id] = i
	}
	mut path := []int{}
	for i in 0 .. objects.len {
		mut j := i
		for !objects[j].world.composed {
			parent := s.parents[objects[j].id]
			if parent == 0 { break }
			path << j
			j = indices[parent] or { return error('missing parent') }
		}
		for path.len > 0 {
			k := path.pop()
			world := objects[j].pose().compose(objects[k].transform.pose())
			objects[k] = Object{ ...objects[k], world: world }
			j = k
		}
	}
	return Scene{ ...s, objects: objects, parents: map[u32]u32{} }
}

pub fn (s &Scene) collision_bounds(id u32) ?Aabb {
	if s.parents.len == 0 { return s.object(id)?.collision_bounds() }
	world := s.world_scene() or { return none }
	return world.object(id)?.collision_bounds()
}

pub fn (s &Scene) local_to_world(id u32, point Vec3) !Vec3 {
	mut p := point
	mut i := id
	for {
		obj := s.object(i) or { return error('unknown object') }
		p = obj.transform.point(p)
		i = s.parents[i]
		if i == 0 { break }
	}
	if !p.finite() { return error('invalid point') }
	return p
}

pub fn (s &Scene) world_to_local(id u32, point Vec3) !Vec3 {
	mut path := []Transform{}
	mut i := id
	for {
		obj := s.object(i) or { return error('unknown object') }
		path << obj.transform
		i = s.parents[i]
		if i == 0 { break }
	}
	mut p := point
	for path.len > 0 {
		t := path.pop()
		p = t.local_vector(p - t.position) or { return error('singular transform') }
	}
	if !p.finite() { return error('invalid point') }
	return p
}
