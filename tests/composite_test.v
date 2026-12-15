module main

import math
import v3d

fn test_canvas_coverage_and_compositing() {
	mut c := v3d.new_canvas(2, 1)!
	c.rect(-1, 0, 2, 2, 0xff0000, 255)
	c.mask(0, 0, 2, 1, [u8(128), 64], 0x0000ff)
	t := c.take_texture()
	assert c.width == 0
	assert t.width == 2 && t.height == 1
	assert t.coverage(0, 0) == 255
	assert t.coverage(1, 0) == 64
	assert t.coverage(-1, 0) == 0
	mut f := v3d.new_frame(2, 1)!
	f.draw_sprite(t, 1, 0.5, 2, 1, 0, v3d.Blend{})
	f.finish_linear(v3d.Grade{})
	assert f.rgb() == [u8(127), 0, 128, 0, 0, 64]
}

fn test_panel_blends_once_and_respects_depth() {
	mut f := v3d.new_frame(5, 5)!
	f.begin(v3d.Camera{ lens: v3d.Lens{ fov: 90 } }, v3d.Color{})!
	f.draw_point(v3d.vec3(0, 0, -1), 0, color: v3d.color(0, 0, 1), object_id: 7)
	tex := v3d.texture_alpha(1, 1, [u8(255), 0, 0], [u8(128)])!
	p := v3d.Panel{ center: v3d.vec3(0, 0, -2), width: 5, height: 5 }
	f.draw_panel(tex, p, v3d.Blend{})
	f.finish_linear(v3d.Grade{})
	for i in 0 .. 25 {
		assert f.rgb()[3 * i] == if i == 12 { 0 } else { 128 }
	}
	f.draw_panel(tex, p, opacity: 0.5, additive: true, ignore_depth: true)
	f.finish_linear(v3d.Grade{})
	assert f.rgb()[36..39] == [u8(64), 0, 255]
	assert f.pick(2, 2)?.object_id == 7
	assert f.pick(1, 1) == none
}

fn test_panel_clips_crossing_near_plane_and_premultiplies_alpha() {
	mut f := v3d.new_frame(3, 3)!
	tex := v3d.texture_alpha(2, 1, [u8(255), 0, 0, 0, 255, 0], [u8(0), 255])!
	f.draw_sprite(tex, 1.5, 1.5, 3, 3, 0, v3d.Blend{})
	f.finish_linear(v3d.Grade{})
	assert f.rgb()[12..15] == [u8(0), 128, 0]
	f.begin(v3d.Camera{}, v3d.Color{})!
	f.draw_panel(tex, v3d.Panel{ center: v3d.vec3(0, 0, -0.5), width: 3, height: 2, right: v3d.vec3(0.8, 0, -0.6) }, v3d.Blend{})
	f.finish_linear(v3d.Grade{})
	assert f.rgb()[13] > 0
}

fn test_composite_filters_are_reusable_on_small_frames() {
	mut f := v3d.new_frame(3, 1)!
	f.filter(fn (x int, y int, c v3d.Color) v3d.Color { return v3d.color(f32(x) * 0.5, 0, 0) })
	f.shift_rows(-1, 2, -1)
	f.pan_blur(1, 0, false)
	f.zoom_blur(1, 0, 0, 0)
	f.finish_linear(v3d.Grade{})
	assert f.rgb() == [u8(0), 0, 0, 128, 0, 0, 255, 0, 0]
	mut glow := v3d.new_frame(1, 1)!
	glow.highlights(f, 0.25)
	glow.soften(20)
	f.composite(glow, additive: true)
	f.finish_linear(v3d.Grade{})
	assert f.rgb()[0] == 64
	f.depth_blur(1, 1, 1)
	f.finish(v3d.PostProcess{ bloom: 0.4 })
	assert f.rgb()[0] > 64
}

fn test_camera_roll_easing_and_natural_spline() {
	mut cam := v3d.Camera{}
	cam.bank(math.pi / 2)
	assert math.abs(cam.right().y - 1) < 0.00001
	assert v3d.progress(-1, 0, 1, .linear) == 0
	assert v3d.progress(1, 0, 1, .smooth) == 1
	assert v3d.progress(0.5, 0, 1, .in_out_cubic) == 0.5
	assert v3d.progress(0.6, 0, 1, .out_back) > 1
	path := v3d.spline([v3d.Waypoint{0, v3d.vec3(0, 0, 0)}, v3d.Waypoint{1, v3d.vec3(1, 1, 0)},
		v3d.Waypoint{2, v3d.vec3(2, 0, 0)}])!
	assert path.sample(-1) == v3d.Vec3{}
	assert path.sample(0.5) == v3d.vec3(0.5, 0.6875, 0)
	assert path.sample(1) == v3d.vec3(1, 1, 0)
	assert path.sample(9) == v3d.vec3(2, 0, 0)
	if _ := v3d.spline([v3d.Waypoint{}, v3d.Waypoint{}]) {
		assert false
	}
}

fn test_polyline_follows_distance_including_short_segments() {
	a, b, c := v3d.vec3(-1, 0, -2), v3d.vec3(0, 0, -2), v3d.vec3(0, 3, -2)
	path := v3d.polyline([a, b, b, c])!
	assert path.length == 4
	assert path.sample(0.25) == b
	assert path.sample(0.5) == v3d.vec3(0, 1, -2)
	assert path.sample(2) == c
	if _ := v3d.polyline([a, a]) {
		assert false
	}
	mut f := v3d.new_frame(20, 20)!
	f.begin(v3d.Camera{ lens: v3d.Lens{ fov: 90 } }, v3d.Color{})!
	f.draw_polyline(path, 0.5, 1, object_id: 5)
	assert f.pick(10, 6)?.object_id == 5
	assert f.pick(10, 2) == none
}

fn test_composite_reuses_bilinear_spans_without_repeating_rows() {
	mut layer := v3d.new_frame(2, 2)!
	layer.filter(fn (x int, y int, _ v3d.Color) v3d.Color { return v3d.color(x, y, 0) })
	mut dst := v3d.new_frame(4, 4)!
	dst.composite(layer, v3d.Blend{})
	dst.finish_linear(v3d.Grade{})
	values := [u8(0), 64, 191, 255]
	for y in 0 .. 4 {
		for x in 0 .. 4 {
			i := (y * 4 + x) * 3
			assert dst.rgb()[i] == values[x]
			assert dst.rgb()[i + 1] == values[y]
		}
	}
}

fn test_points_refresh_cached_footprints_and_keep_zero_radius_sharp() {
	mut f := v3d.new_frame(9, 9)!
	for r in [f32(1), 0, 3, 1] {
		f.begin(v3d.Camera{}, v3d.Color{})!
		f.draw_point(v3d.vec3(0, 0, -1), r, v3d.Stroke{})
		f.finish_linear(v3d.Grade{})
		assert f.rgb()[40 * 3] == 255
		assert f.rgb()[39 * 3] == f.rgb()[41 * 3]
		assert f.rgb()[41 * 3] == if r == 0 { 0 } else { int(255 * math.exp(-1 / (r * r)) + 0.5) }
	}
}

fn test_canvas_rectangle_clips_and_copies_each_plane() {
	mut c := v3d.new_canvas(4, 4)!
	c.rect(-1, 1, 3, 99, 0xff8000, 128)
	c.rect(10, 0, 10, 10, 0, 255)
	t := c.take_texture()
	for y in 0 .. 4 {
		for x in 0 .. 4 {
			filled := y > 0 && x < 2
			assert t.coverage(x, y) == if filled { 128 } else { 0 }
			assert t.sample(f32(x) / 4, f32(y) / 4).r == if filled { 1 } else { 0 }
		}
	}
}
