module main

import v3d

fn test_sampling_modes() ! {
	base := v3d.texture_alpha(2, 1, [u8(128), 0, 0, 0, 0, 255], [u8(255), 0])!
	t := base.with_sampling(.mirror, .clamp, .srgb, true)
	assert t.sample(-0.2, 0).r > 0.21 && t.sample(-0.2, 0).r < 0.22
	assert t.sample(1.2, 0).b == 1
	assert t.alpha_at(1.2, 0) == 0 && base.alpha_at(1.2, 0) == 255
	assert t.sample_linear(1, 0).b == 1
	assert t.mip_count() == 2 && t.mip_level(1)?.alpha_at(0, 0) == 128
	assert t.mip_level(1)?.sample(0, 0).b == 0
	edge := base.with_sampling(.clamp, .repeat, .linear, false)
	assert edge.sample(2, 0).b == 1 && edge.sample(-1, 0).r > 0.5
	odd := v3d.texture(3, 1, [u8(0), 0, 0, 0, 0, 0, 255, 255, 255])!
	assert odd.with_sampling(.repeat, .repeat, .linear, true).mip_level(1)?.sample(0, 0).rgb24() == 0x555555
}

fn test_automatic_mip_selection() ! {
	base := v3d.texture(64, 64, []u8{len: 64 * 64 * 3, init: if (index / 3) % 2 == 0 {
		u8(255)
	} else {
		u8(0)
	}})!
	t := base.with_sampling(.repeat, .repeat, .linear, true)
	mut f := v3d.new_frame(16, 16)!
	f.begin(v3d.Camera{ lens: v3d.Lens{ ortho_height: 2 } }, v3d.Color{})!
	for face in v3d.quad(v3d.vec3(-1, 1, -2), v3d.vec3(1, 1, -2), v3d.vec3(1, -1, -2), v3d.vec3(-1, -1, -2)) {
		f.draw_triangle(face, v3d.Material{ texture: t, unlit: true }, 1)
	}
	f.finish_linear(v3d.Grade{})
	assert f.rgb().all(it == 128)
}
