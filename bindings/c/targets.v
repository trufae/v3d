module v3d_c

import v3d

@[export:'v3d_frame_to_texture']
fn frame_texture(f &v3d.Frame) &v3d.Texture {
	if !owns_frame(f) { return unsafe { nil } }
	t := f.to_texture() or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_texture(t)
}

fn (r CRect) rect() v3d.PixelRect {
	return v3d.PixelRect{r.x, r.y, r.width, r.height}
}

@[export:'v3d_frame_draw_view']
fn draw_view(mut f v3d.Frame, s &CScene, c &CCamera, span f32, options &CRenderOptionsV2, viewport CRect, scissor &CRect) bool {
	if !owns_frame(f) || !owns_scene(s) { return false }
	if isnil(c) { return fail(.invalid_argument, 'missing camera') }
	camera := if span == 0 {
		c.camera() or { return fail(.invalid_argument, err.msg()) }
	} else {
		ortho(c, span) or { return fail(.invalid_argument, err.msg()) }
	}
	mut clip := ?v3d.PixelRect(none)
	if !isnil(scissor) { clip = scissor.rect() }
	f.draw_view(&s.data, camera, config_v2(options), viewport.rect(), clip) or { return fail(.invalid_argument, err.msg()) }
	return true
}
