module ggframe

import gg
import math
import sokol.gfx
import v3d

pub struct Presenter {
pub mut:
	filter       gg.TextureFilter = .nearest
	pixel_aspect f32              = 1 // Displayed pixel width divided by pixel height.
mut:
	image_id       int = -1
	width          int
	height         int
	rgba           []u8
	dirty          bool
	applied_filter gg.TextureFilter
}

// present copies the frame into a reusable upload buffer. The next draw uploads it.
pub fn (mut p Presenter) present(frame &v3d.Frame) ! {
	p.present_rgb(frame.rgb(), frame.width, frame.height)!
}

// present_rgb stages a packed RGB8 image for the next draw.
pub fn (mut p Presenter) present_rgb(rgb []u8, width int, height int) ! {
	if width <= 0 || height <= 0 {
		return error('create a frame before presenting')
	}
	if rgb.len % 3 != 0 || i64(width) * height != rgb.len / 3 {
		return error('frame dimensions do not match the RGB buffer')
	}
	count := width * height
	if p.rgba.len != count * 4 {
		p.rgba = []u8{len: count * 4, init: 255}
	}
	for i in 0 .. count {
		p.rgba[i * 4] = rgb[i * 3]
		p.rgba[i * 4 + 1] = rgb[i * 3 + 1]
		p.rgba[i * 4 + 2] = rgb[i * 3 + 2]
	}
	p.width, p.height = width, height
	p.dirty = true
}

// draw fits the frame into the viewport. Call inside the draw callback of one gg context.
pub fn (mut p Presenter) draw(mut ctx gg.Context, viewport gg.Rect) {
	if p.width == 0 || viewport.width <= 0 || viewport.height <= 0 {
		return
	}
	filter := if p.filter == .linear { gfx.Filter.linear } else { gfx.Filter.nearest }
	if p.image_id >= 0 {
		image := ctx.get_cached_image_by_idx(p.image_id)
		if image.width != p.width || image.height != p.height {
			p.release(mut ctx)
		}
	}
	if p.image_id < 0 {
		p.image_id = ctx.new_streaming_image(p.width, p.height, 4, gg.StreamingImageConfig{
			min_filter: filter
			mag_filter: filter
		})
		p.applied_filter = p.filter
		p.dirty = true
	} else if p.applied_filter != p.filter {
		mut image := ctx.get_cached_image_by_idx(p.image_id)
		gfx.destroy_sampler(image.ssmp)
		image.ssmp = gfx.make_sampler(&gfx.SamplerDesc{
			min_filter: filter
			mag_filter: filter
			wrap_u:     .clamp_to_edge
			wrap_v:     .clamp_to_edge
		})
		p.applied_filter = p.filter
	}
	if p.dirty {
		ctx.update_pixel_data(p.image_id, &p.rgba[0])
		p.dirty = false
	}
	pixel_aspect := if p.pixel_aspect > 0 && math.is_finite(p.pixel_aspect) {
		p.pixel_aspect
	} else {
		f32(1)
	}
	display_width := f32(p.width) * pixel_aspect
	scale := math.min(viewport.width / display_width, viewport.height / p.height)
	width, height := display_width * scale, p.height * scale
	ctx.draw_image_by_id(viewport.x + (viewport.width - width) / 2,
		viewport.y + (viewport.height - height) / 2, width, height, p.image_id)
}

// release frees the texture while the drawing context is active.
pub fn (mut p Presenter) release(mut ctx gg.Context) {
	if p.image_id >= 0 {
		ctx.remove_cached_image_by_idx(p.image_id)
		p.image_id = -1
	}
}
