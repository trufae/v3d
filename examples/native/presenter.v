module main

import gg
import math
import sokol.gfx
import v3d

struct WindowPresenter {
mut:
	context &gg.Context = unsafe { nil }
	image   int
	rgba    []u8
	filter  gg.TextureFilter = .nearest
	nearest gfx.Sampler
	linear  gfx.Sampler
}

fn (mut p WindowPresenter) init(width int, height int) {
	p.image = p.context.new_streaming_image(width, height, 4, gg.StreamingImageConfig{
		min_filter: .nearest
		mag_filter: .nearest
	})
	p.nearest = p.context.get_cached_image_by_idx(p.image).ssmp
	p.linear = gfx.make_sampler(&gfx.SamplerDesc{
		min_filter: .linear
		mag_filter: .linear
		wrap_u:     .clamp_to_edge
		wrap_v:     .clamp_to_edge
	})
	p.rgba = []u8{len: width * height * 4, init: 255}
}

fn (mut p WindowPresenter) present(frame &v3d.Frame) ! {
	rgb := frame.rgb()
	for i in 0 .. frame.width * frame.height {
		p.rgba[i * 4] = rgb[i * 3]
		p.rgba[i * 4 + 1] = rgb[i * 3 + 1]
		p.rgba[i * 4 + 2] = rgb[i * 3 + 2]
	}
	p.context.update_pixel_data(p.image, &p.rgba[0])
	p.repaint(frame.width, frame.height)
}

fn (mut p WindowPresenter) repaint(frame_width int, frame_height int) {
	size := p.context.window_size()
	if size.width <= 0 || size.height <= 0 {
		return
	}
	mut image := p.context.get_cached_image_by_idx(p.image)
	sampler := if p.filter == .linear { p.linear } else { p.nearest }
	if image.ssmp.id != sampler.id {
		image.ssmp = sampler
		gg.set_window_title(viewer_title(p.filter))
	}
	scale := math.min(f32(size.width) / frame_width, f32(size.height) / frame_height)
	width, height := frame_width * scale, frame_height * scale
	p.context.begin()
	p.context.draw_image_by_id((size.width - width) / 2, (size.height - height) / 2,
		width, height, p.image)
	p.context.end()
}
