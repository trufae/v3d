module v3d_c

import v3d

@[export: 'v3d_canvas_new']
fn canvas_new(width i32, height i32) &v3d.Canvas {
	canvas := v3d.new_canvas(width, height) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	handle := &v3d.Canvas{...canvas}
	mut ctx := current_context()
	ctx.canvases[uint(handle)] = handle
	return handle
}

@[export: 'v3d_canvas_free']
fn canvas_free(c &v3d.Canvas) {
	if isnil(c) || !owns_canvas(c) { return }
	mut ctx := current_context()
	ctx.canvases.delete(uint(c))
}

fn writable_canvas(c &v3d.Canvas) bool {
	if !owns_canvas(c) { return false }
	if c.width == 0 { return fail(.invalid_argument, 'canvas already transferred') }
	return true
}

@[export: 'v3d_canvas_paint']
fn canvas_paint(mut c v3d.Canvas, x i32, y i32, rgb u32, alpha u8) bool {
	if !writable_canvas(c) { return false }
	c.paint(x, y, rgb, alpha)
	return true
}

@[export: 'v3d_canvas_rect']
fn canvas_rect(mut c v3d.Canvas, r CRect, rgb u32, alpha u8) bool {
	if !writable_canvas(c) { return false }
	if r.width <= 0 || r.height <= 0 { return fail(.invalid_argument, 'invalid rectangle') }
	c.rect(r.x, r.y, r.width, r.height, rgb, alpha)
	return true
}

@[export: 'v3d_canvas_mask']
fn canvas_mask(mut c v3d.Canvas, r CRect, rgb u32, data &u8, length uint) bool {
	if !writable_canvas(c) { return false }
	if r.width <= 0 || r.height <= 0 || isnil(data) || length > max_i32
		|| i64(r.width) * r.height != i64(length) {
		return fail(.invalid_argument, 'expected one coverage byte per mask pixel')
	}
	c.mask(r.x, r.y, r.width, r.height, unsafe { data.vbytes(int(length)) }, rgb)
	return true
}

@[export: 'v3d_canvas_take_texture']
fn canvas_take_texture(mut c v3d.Canvas) &v3d.Texture {
	if !writable_canvas(c) { return unsafe { nil } }
	return retain_texture(c.take_texture())
}

@[export: 'v3d_texture_coverage']
fn texture_coverage(t &v3d.Texture, x i32, y i32) u8 {
	if !owns_texture(t) { return 0 }
	return t.coverage(x, y)
}
