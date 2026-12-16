module main

import v3d

fn test_hierarchy() ! {
	mut s := v3d.Scene{}
	m := v3d.box(v3d.vec3(1, 1, 1))
	s.add_object(v3d.Object{ id: 1, mesh: m, collider: m.bounds() })!
	s.add_group(2)!
	s.add_group(3)!
	s.set_parent(1, 2)!
	s.set_parent(2, 3)!
	s.set_transform(3, v3d.Transform{ position: v3d.vec3(0, 0, -5), scale_xyz: v3d.vec3(2, 1, 1) })!
	s.set_transform(2, v3d.Transform{ rotation: v3d.vec3(0, 0, 0.7) })!
	p := v3d.vec3(1, 2, 3)
	world := s.local_to_world(1, p)!
	local := s.world_to_local(1, world)!
	assert (local - p).length() < 0.00001
	assert s.collision_bounds(1)?.max.x > 1.3
	assert s.sweep(v3d.Vec3{}, v3d.vec3(0, 0, -10), v3d.Vec3{})?.object_id == 1
	assert s.raycast(v3d.Ray{v3d.Vec3{}, v3d.vec3(0, 0, -1)}, 10)?.object_id == 1
	mut f := v3d.new_frame(64, 64)!
	for shadows in [true, false] {
		f.render(&s, v3d.Camera{}, v3d.RenderOptions{ shadows: shadows })!
		assert f.pick(32, 32)?.object_id == 1
	}
	s.set_transform(3, v3d.Transform{ position: v3d.vec3(30, 0, -5) })!
	f.render(&s, v3d.Camera{}, v3d.RenderOptions{})!
	assert f.pick(32, 32) == none
	s.remove_object(2)!
	assert s.parent(1)? == 0
}
