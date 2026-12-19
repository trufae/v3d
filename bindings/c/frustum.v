module v3d_c

import v3d

@[export: 'v3d_frustum_new']
fn frustum_new(c &CCamera, width i32, height i32) voidptr {
	if isnil(c) {
		return invalid_handle('missing camera')
	}
	view := c.camera() or { return invalid_handle(err.msg()) }
	return retain_frustum(view, width, height)
}

fn retain_frustum(view v3d.Camera, width i32, height i32) voidptr {
	f := view.frustum(width, height) or { return invalid_handle(err.msg()) }
	handle := &v3d.Frustum{...f}
	mut ctx := current_context()
	ctx.frustums[uint(handle)] = handle
	return handle
}

@[export: 'v3d_frustum_intersects']
fn frustum_intersects(f &v3d.Frustum, bounds &v3d.Aabb) bool {
	if !owns_frustum(f) { return false }
	if isnil(bounds) || !finite_vec(bounds.min) || !finite_vec(bounds.max)
		|| bounds.min.x > bounds.max.x || bounds.min.y > bounds.max.y || bounds.min.z > bounds.max.z {
		return fail(.invalid_argument, 'expected finite ordered bounds')
	}
	return f.intersects(*bounds)
}

@[export: 'v3d_frustum_free']
fn frustum_free(f &v3d.Frustum) {
	if isnil(f) || !owns_frustum(f) { return }
	mut ctx := current_context()
	ctx.frustums.delete(uint(f))
}
