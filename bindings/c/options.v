module v3d_c

import v3d

struct CRenderOptionsV2 {
	exposure f32
	bloom f32
	reflections bool
	bump_mapping bool
	bilinear_textures bool
	fog bool
	shadows bool
	depth_prepass bool
	track_triangles bool
}

@[export: 'v3d_render_options_v2_default']
fn default_options_v2() CRenderOptionsV2 {
	o := v3d.RenderOptions{}
	return CRenderOptionsV2{
		exposure: o.post_process.exposure
		bloom: o.post_process.bloom
		reflections: o.reflections
		bump_mapping: o.bump_mapping
		bilinear_textures: o.bilinear_textures
		fog: o.fog
		shadows: o.shadows
		depth_prepass: o.depth_prepass
		track_triangles: o.track_triangles
	}
}

fn config_v2(o &CRenderOptionsV2) v3d.RenderOptions {
	if isnil(o) { return v3d.RenderOptions{} }
	return v3d.RenderOptions{
		post_process: v3d.PostProcess{exposure: o.exposure, bloom: o.bloom}
		reflections: o.reflections
		bump_mapping: o.bump_mapping
		bilinear_textures: o.bilinear_textures
		fog: o.fog
		shadows: o.shadows
		depth_prepass: o.depth_prepass
		track_triangles: o.track_triangles
	}
}

@[export: 'v3d_frame_render_v2']
fn frame_render_v2(mut frame v3d.Frame, scene &CScene, camera &CCamera, options &CRenderOptionsV2) bool {
	return render_frame(mut frame, scene, camera, config_v2(options))
}

@[export: 'v3d_frame_draw_scene_v2']
fn draw_scene_v2(mut frame v3d.Frame, scene &CScene, options &CRenderOptionsV2) bool {
	return draw_configured(mut frame, scene, config_v2(options))
}

@[export: 'v3d_frame_triangle_at']
fn triangle_at(frame &v3d.Frame, x i32, y i32, out &u32) bool {
	if !owns_frame(frame) { return false }
	if isnil(out) { return fail(.invalid_argument, 'missing frame or output') }
	index := frame.triangle_at(x, y) or { return fail(.not_found, 'no tracked triangle') }
	unsafe { *out = u32(index) }
	return true
}
