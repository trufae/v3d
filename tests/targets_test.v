module main

import v3d

fn test_views_and_snapshot() ! {
	mut f := v3d.new_frame(64, 32)!
	s := v3d.Scene{ objects: [v3d.Object{ id: 8, mesh: v3d.box(v3d.vec3(1, 1, 1)) }], background: v3d.color(1, 0, 0) }
	camera := v3d.look_at(v3d.vec3(0, 0, 3), v3d.Vec3{}, v3d.Lens{})
	f.begin(camera, v3d.color(0, 0, 1))!
	f.draw_view(&s, camera, v3d.RenderOptions{ track_triangles: true }, v3d.PixelRect{0, 0, 32, 32}, none)!
	f.draw_view(&s, camera, v3d.RenderOptions{}, v3d.PixelRect{32, 0, 32, 32}, v3d.PixelRect{48, 0, 20, 32})!
	assert f.pick(16, 16)?.object_id == 8
	assert f.triangle_at(16, 16) != none
	assert f.pick(47, 16) == none
	assert f.pick(48, 16)?.object_id == 8
	assert f.triangle_at(48, 16) == none
	f.finish_linear(v3d.Grade{})
	t := f.to_texture()!
	f.resize(1, 1)!
	assert t.sample(0, 0).r == 1 && t.sample(0.55, 0).b == 1
}
