module main

import v3d

fn test_project_round_trip_and_raycast() ! {
	mut c := v3d.look_at(v3d.vec3(3, 2, 4), v3d.Vec3{}, v3d.Lens{shift_y: 0.2})
	c.bank(0.35)
	mut f := v3d.new_frame(120, 80)!
	f.begin(c, v3d.Color{})!
	point := v3d.vec3(0.3, 0.4, 0.2)
	p := f.project(point)?
	assert (f.unproject(p)? - point).length() < 0.00001
	ray := c.ray(120, 80, p.x, p.y)!
	assert (ray.direction - (point - c.position).normalized()).length() < 0.00001
	assert f.unproject(v3d.Projection{}) == none
	mask := v3d.texture_alpha(1, 1, [u8(1), 2, 3], [u8(0)])!
	mesh := v3d.plane(2, 2)!
	scene := v3d.Scene{objects: [
		v3d.Object{mesh: mesh, material: v3d.Material{texture: mask, alpha_test: 0.5}},
		v3d.Object{id: 7, mesh: mesh, transform: v3d.Transform{position: v3d.vec3(0, -2, 0)}},
	]}
	hit := scene.raycast(v3d.Ray{origin: v3d.vec3(0.5, 1, -0.5), direction: v3d.vec3(0, -2, 0)}, 10)?
	assert hit.object_id == 7 && hit.triangle_index == 1
	assert hit.distance == 3 && hit.u == 0.75 && hit.v == 0.75
}
