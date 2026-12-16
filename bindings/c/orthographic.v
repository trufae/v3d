module v3d_c

import v3d
import math

fn ortho(c &CCamera, height f32) !v3d.Camera {
	if isnil(c) || !math.is_finite(height) || height <= 0 {
		return error('expected camera and positive view height')
	}
	mut camera := c.camera()!
	camera.lens = v3d.Lens{ ...camera.lens, ortho_height: height }
	return camera
}

@[export: 'v3d_frame_begin_ortho']
fn begin_ortho(mut f v3d.Frame, c &CCamera, height f32, bg v3d.Color) bool {
	if !owns_frame(f) { return false }
	camera := ortho(c, height) or { return fail(.invalid_argument, err.msg()) }
	f.begin(camera, bg) or { return fail(.invalid_argument, err.msg()) }
	return true
}

@[export: 'v3d_frame_render_ortho']
fn render_ortho(mut f v3d.Frame, s &CScene, c &CCamera, height f32, o &CRenderOptionsV2) bool {
	if !owns_frame(f) || !owns_scene(s) { return false }
	camera := ortho(c, height) or { return fail(.invalid_argument, err.msg()) }
	f.render(&s.data, camera, config_v2(o)) or { return fail(.render_error, err.msg()) }
	return true
}

@[export: 'v3d_camera_ray_ortho']
fn ray_ortho(c &CCamera, height f32, w i32, h i32, x f32, y f32, mut out v3d.Ray) bool {
	if isnil(&out) { return fail(.invalid_argument, 'missing ray output') }
	camera := ortho(c, height) or { return fail(.invalid_argument, err.msg()) }
	out = camera.ray(w, h, x, y) or { return fail(.invalid_argument, err.msg()) }
	return true
}

@[export: 'v3d_frustum_new_ortho']
fn frustum_ortho(c &CCamera, height f32, w i32, h i32) &v3d.Frustum {
	camera := ortho(c, height) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_frustum(camera, w, h)
}
