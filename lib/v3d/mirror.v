module v3d

import math

pub struct MirrorPlane {
pub:
	point  Vec3
	normal Vec3 = Vec3{0, 1, 0}
}

// Blended faces don't participate in the depth prepass, so a translucent
// mirror needs the full reflected view.
fn (mut f Frame) prepare_mirror_mask(scene &Scene, options RenderOptions) {
	if !options.reflections || scene.mirror == none
		|| scene.objects.any(it.material.reflection.mode == .planar
		&& it.material.reflection.amount() > 0 && it.material.blended()) {
		f.mirror_mask.clear()
	} else if f.mirror_mask.len != f.depths.len {
		f.mirror_mask = []bool{len: f.depths.len}
	} else {
		for i in 0 .. f.mirror_mask.len { f.mirror_mask[i] = false }
	}
}

fn (mut f Frame) render_mirror(scene &Scene, main_context RenderContext, options RenderOptions) ![]Color {
	mirror_plane := scene.mirror or { return []Color{} }
	masked := options.depth_prepass && f.mirror_mask.len > 0
	if masked && !f.mirror_mask.contains(true) { return []Color{} }
	if !scene.objects.any(it.material.reflection.mode == .planar && it.material.reflection.amount() > 0) {
		return []Color{}
	}
	normal := mirror_plane.normal.normalized()
	distance := normal.dot(f.view.eye - mirror_plane.point)
	if distance == 0 || !math.is_finite(distance) {
		return []Color{}
	}
	if isnil(f.mirror) {
		mut mirror := &Frame{}
		mirror.resize(f.width, f.height)!
		f.mirror = mirror
	}
	mut mirror := f.mirror
	view := View{
		...f.view
		eye:     f.view.eye - normal.scale(2 * distance)
		right:   reflect_vector(f.view.right, normal)
		up:      reflect_vector(f.view.up, normal)
		forward: reflect_vector(f.view.forward, normal)
	}
	// Cast only from the same side of the plane as the real camera.
	side := if distance < 0 { normal.scale(-1) } else { normal }
	clip := Plane{
		normal: vec3(side.dot(view.right), side.dot(view.up), side.dot(view.forward))
		offset: side.dot(view.eye - mirror_plane.point) - 0.0001
	}
	context := RenderContext{
		...main_context
		eye:  view.eye
		parallel: if view.orthographic { view.forward } else { Vec3{} }
		clip: clip
		fog:  Fog{}
	}
	mirror.view = view
	mirror.planes = f.planes
	mirror.workers = f.workers
	mirror.set_culling(f.frustum_culling, f.backface_culling)
	mirror.clear(scene.background)
	if masked {
		// All visible depths are positive. Reject unused samples before shading.
		for i, visible in f.mirror_mask {
			if !visible { mirror.depths[i] = 0 }
		}
	}
	mirror.collect_stats = f.collect_stats
	if f.collect_stats { mirror.stats = f.stats }
	mirror.draw_objects(scene, &context, options)
	if f.collect_stats { f.stats = mirror.stats }
	return mirror.colors
}

fn reflect_vector(direction Vec3, normal Vec3) Vec3 {
	return direction - normal.scale(2 * direction.dot(normal))
}
