module main

import v3d

fn test_overlay_clips_scales_and_blends_flipped_texels() {
	mut frame := v3d.new_frame(3, 2) or { panic(err) }
	frame.finish(v3d.PostProcess{})
	texture := v3d.texture_alpha(2, 1, [u8(200), 0, 0, 0, 100, 0], [u8(128), 255]) or {
		panic(err)
	}
	frame.overlay(&texture, v3d.PixelRect{-1, 0, 4, 2}, flip_x: true)
	row := [u8(0), 100, 0, 100, 0, 0, 100, 0, 0]
	assert frame.rgb() == row.repeat(2)
	assert frame.pick(0, 0) == none
	frame.finish(v3d.PostProcess{})
	assert frame.rgb() == []u8{len: 18}
}

fn test_frustum_keeps_flat_bounds_at_the_view_edge() {
	camera := v3d.Camera{}
	frustum := camera.frustum(100, 100) or { panic(err) }
	assert frustum.intersects(v3d.aabb(v3d.vec3(5, 0, -10), v3d.vec3(7, 0, -10)))
	assert !frustum.intersects(v3d.aabb(v3d.vec3(6, 0, -10), v3d.vec3(7, 0, -10)))
	assert !frustum.intersects(v3d.aabb(v3d.vec3(-2, -2, 1), v3d.vec3(2, 2, 3)))
}

fn test_shifted_lens_moves_projection_and_clipping_together() {
	camera := v3d.Camera{ lens: v3d.Lens{ fov: 90, shift_y: -0.25 } }
	mut frame := v3d.new_frame(100, 100)!
	frame.begin(camera, v3d.Color{})!
	center := frame.project(v3d.vec3(0, 0, -10)) or { panic('missing center') }
	assert center.x == 50 && center.y == 25
	frustum := camera.frustum(100, 100)!
	assert !frustum.intersects(v3d.aabb(v3d.vec3(-2, 6, -10), v3d.vec3(2, 6, -10)))
	assert frustum.intersects(v3d.aabb(v3d.vec3(-2, -11, -10), v3d.vec3(2, -11, -10)))
	frame.draw_point(v3d.vec3(0, -11, -10), 0, object_id: 7)
	assert (frame.pick(50, 80) or { panic('missing point') }).object_id == 7
}
