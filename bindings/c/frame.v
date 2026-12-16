module v3d_c

import math
import v3d

struct CCamera {
mut:
	position  v3d.Vec3
	target    v3d.Vec3
	up        v3d.Vec3
	fov       f32
	near_clip f32
	far_clip  f32
	shift_y   f32
}

struct CRenderOptions {
	exposure      f32
	bloom         f32
	shadows       bool
	depth_prepass bool
}

@[export: 'v3d_render_options_default']
fn default_options() CRenderOptions {
	return CRenderOptions{ exposure: v3d.PostProcess{}.exposure }
}

@[export: 'v3d_look_at']
fn look_at(position v3d.Vec3, target v3d.Vec3) CCamera {
	lens := v3d.Lens{}
	// At the poles world Y cannot determine roll. Use the native zero-roll basis.
	delta := target - position
	up := if math.max(math.abs(delta.x), math.abs(delta.z)) <= 2e-6 * math.abs(delta.y) {
		v3d.look_at(position, target, lens).up()
	} else {
		v3d.vec3(0, 1, 0)
	}
	return CCamera{position, target, up, lens.fov, lens.near, lens.far, lens.shift_y}
}

fn (c &CCamera) camera() !v3d.Camera {
	return v3d.look_at_with_up_checked(c.position, c.target, c.up, v3d.Lens{
		fov:     c.fov
		near:    c.near_clip
		far:     c.far_clip
		shift_y: c.shift_y
	})
}

@[export: 'v3d_frame_new']
fn frame_new(width i32, height i32) &v3d.Frame {
	mut frame := &v3d.Frame{}
	frame.resize(width, height) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	mut ctx := current_context()
	ctx.frames[uint(frame)] = frame
	return frame
}

@[export: 'v3d_frame_free']
fn frame_free(frame &v3d.Frame) {
	if isnil(frame) || !owns_frame(frame) { return }
	mut ctx := current_context()
	ctx.frames.delete(uint(frame))
}

@[export: 'v3d_frame_resize']
fn frame_resize(mut frame v3d.Frame, width i32, height i32) bool {
	if !owns_frame(frame) { return false }
	frame.resize(width, height) or { return fail(.invalid_argument, err.msg()) }
	return true
}

@[export: 'v3d_frame_width']
fn frame_width(frame &v3d.Frame) i32 {
	if !owns_frame(frame) { return 0 }
	return frame.width
}

@[export: 'v3d_frame_height']
fn frame_height(frame &v3d.Frame) i32 {
	if !owns_frame(frame) { return 0 }
	return frame.height
}

@[export: 'v3d_frame_rgb']
fn frame_rgb(frame &v3d.Frame) &u8 {
	if !owns_frame(frame) { return unsafe { nil } }
	return frame.rgb().data
}

@[export: 'v3d_frame_project']
fn frame_project(frame &v3d.Frame, point v3d.Vec3, mut out v3d.Projection) bool {
	if !owns_frame(frame) { return false }
	if isnil(&out) { return fail(.invalid_argument, 'missing frame or output') }
	out = frame.project(point) or { return fail(.not_found, 'point outside projection depth') }
	return true
}

@[export: 'v3d_frame_pick']
fn frame_pick(frame &v3d.Frame, x i32, y i32, mut out v3d.PixelHit) bool {
	if !owns_frame(frame) { return false }
	if isnil(&out) { return fail(.invalid_argument, 'missing frame or output') }
	out = frame.pick(x, y) or { return fail(.not_found, 'no surface at pixel') }
	return true
}

@[export: 'v3d_frame_render']
fn frame_render(mut frame v3d.Frame, scene &CScene, camera &CCamera, options &CRenderOptions) bool {
	return render_frame(mut frame, scene, camera, render_config(options))
}

fn render_frame(mut frame v3d.Frame, scene &CScene, camera &CCamera, options v3d.RenderOptions) bool {
	if !owns_frame(frame) || !owns_scene(scene) { return false }
	if isnil(camera) { return fail(.invalid_argument, 'missing frame, camera or scene') }
	view := camera.camera() or { return fail(.invalid_argument, err.msg()) }
	frame.render(&scene.data, view, options) or { return fail(.render_error, err.msg()) }
	return true
}

fn render_config(options &CRenderOptions) v3d.RenderOptions {
	mut config := v3d.RenderOptions{}
	if !isnil(options) {
		config.shadows = options.shadows
		config.depth_prepass = options.depth_prepass
		exposure := if options.exposure == 0 { default_options().exposure } else { options.exposure }
		config.post_process = v3d.PostProcess{ exposure: exposure, bloom: options.bloom }
	}
	return config
}

@[export: 'v3d_frame_draw_scene']
fn draw_scene(mut frame v3d.Frame, scene &CScene, options &CRenderOptions) bool {
	return draw_configured(mut frame, scene, render_config(options))
}

fn draw_configured(mut frame v3d.Frame, scene &CScene, options v3d.RenderOptions) bool {
	if !owns_frame(frame) || !owns_scene(scene) { return false }
	frame.draw_scene(&scene.data, options) or { return fail(.render_error, err.msg()) }
	return true
}

@[export: 'v3d_frame_begin']
fn frame_begin(mut frame v3d.Frame, camera &CCamera, background v3d.Color) bool {
	if !owns_frame(frame) { return false }
	if isnil(camera) { return fail(.invalid_argument, 'missing frame or camera') }
	view := camera.camera() or { return fail(.invalid_argument, err.msg()) }
	frame.begin(view, background) or { return fail(.render_error, err.msg()) }
	return true
}

@[export: 'v3d_frame_draw_triangle']
fn draw_triangle(mut frame v3d.Frame, a v3d.Vec3, b v3d.Vec3, c v3d.Vec3, color v3d.Color, id u32) {
	if !owns_frame(frame) { return }
	frame.draw_triangle(v3d.face(a, b, c), v3d.Material{ color: color }, id)
}

@[export: 'v3d_frame_draw_line']
fn draw_line(mut frame v3d.Frame, a v3d.Vec3, b v3d.Vec3, width f32, color v3d.Color, id u32, additive bool) {
	if !owns_frame(frame) { return }
	frame.draw_line(a, b, width, v3d.Stroke{ color: color, object_id: id, additive: additive })
}

@[export: 'v3d_frame_draw_point']
fn draw_point(mut frame v3d.Frame, point v3d.Vec3, radius f32, color v3d.Color, id u32, additive bool) {
	if !owns_frame(frame) { return }
	frame.draw_point(point, radius, v3d.Stroke{ color: color, object_id: id, additive: additive })
}

@[export: 'v3d_frame_finish']
fn frame_finish(mut frame v3d.Frame, exposure f32, bloom f32) {
	if !owns_frame(frame) { return }
	frame.finish(v3d.PostProcess{ exposure: exposure, bloom: bloom })
}

@[export: 'v3d_abi_major']
fn abi_major() u32 {
	return 1
}

@[export: 'v3d_abi_minor']
fn abi_minor() u32 {
	return 4
}

@[export: 'v3d_frame_set_culling']
fn frame_set_culling(mut frame v3d.Frame, frustum bool, backfaces bool) bool {
	if !owns_frame(frame) { return false }
	frame.set_culling(frustum, backfaces)
	return true
}

@[export: 'v3d_frame_set_workers']
fn frame_set_workers(mut frame v3d.Frame, count i32) bool {
	if !owns_frame(frame) { return false }
	frame.set_workers(count) or { return fail(.invalid_argument, err.msg()) }
	return true
}
