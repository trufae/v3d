module v3d

pub struct Object {
	world Pose // Set only on the resolved draw list.
pub:
	id u32 // Use unique nonzero IDs to associate picking and collision hits with objects.
pub mut:
	mesh      Mesh
	material  Material
	transform Transform
	animation ?Animation
	collider  ?Aabb // Optional local-space bounds, independent of the visible mesh.
}

pub struct Scene {
mut:
	parents map[u32]u32
pub mut:
	objects        []Object
	shadow_objects []Object // Additional shadow casters outside the draw list.
	lights         []Light
	ambient        Color = Color{0.25, 0.25, 0.25}
	background     Color
	environment    Texture // Equirectangular reflection map.
	mirror         ?MirrorPlane
	fog            Fog
	fog_volumes    []FogVolume
}

pub struct RenderOptions {
pub mut:
	reflections       bool = true
	bump_mapping      bool = true
	bilinear_textures bool = true
	fog               bool = true
	shadows           bool
	depth_prepass     bool // Resolve visibility before running expensive fragment effects.
	track_triangles   bool
	post_process      PostProcess
}

// RenderConfig accepts PostProcess for compatibility with earlier render calls.
pub type RenderConfig = PostProcess | RenderOptions

// render builds a complete frame. Use RenderOptions for new code.
pub fn (mut f Frame) render(scene &Scene, camera Camera, config RenderConfig) ! {
	options := match config {
		RenderOptions { config }
		PostProcess { RenderOptions{post_process: config} }
	}
	if f.samples > 1 {
		f.draw_supersampled(scene,camera,options)!
	} else {
		f.begin(camera, scene.background)!
		f.draw_scene(scene, options)!
	}
	f.finish(options.post_process)
}

// render_with_options is the original typed entry point.
pub fn (mut f Frame) render_with_options(scene &Scene, camera Camera, options RenderOptions) ! {
	f.render(scene, camera, options)!
}

fn (s &Scene) has_scene_reflection() bool {
	return s.objects.any(it.material.reflection.mode == .scene && it.material.reflection.amount() > 0)
}

// draw_scene draws into the current frame without clearing or converting to RGB.
// The caller supplies the camera and background to begin and post-processing to finish.
pub fn (mut f Frame) draw_scene(scene &Scene, options RenderOptions) ! {
	if f.width == 0 { return error('create a frame before drawing') }
	if scene.parents.len > 0 {
		resolved := scene.world_scene()!
		f.draw_scene(&resolved, options)!
		return
	}
	if f.collect_stats { f.stats.draw_calls++ }
	if options.track_triangles {
		if f.triangles.len != f.colors.len { f.triangles = []int{len: f.colors.len} }
	} else if f.triangles.len > 0 {
		f.triangles = []int{}
	}
	mut context := scene.render_context(f.view, options)
	if options.shadows || (options.reflections && scene.has_scene_reflection()) {
		f.rays.update(scene, options, context.lights)
		context.ray_scene = f.rays
	} else {
		f.rays = RayScene{}
	}
	if options.depth_prepass {
		if f.depth_prepass.len != f.depths.len {
			f.depth_prepass = []f32{len: f.depths.len}
		}
		f.prepare_mirror_mask(scene, options)
		// Keep the incoming depth buffer intact for the color pass.
		copy(mut f.depth_prepass, f.depths)
		f.depth_prepass, f.depths = f.depths, f.depth_prepass
		context.depth_only = true
		f.draw_objects(scene, &context, options)
		f.depth_prepass, f.depths = f.depths, f.depth_prepass
		context.depth_only = false
	}
	// Reflected geometry has its own depths. Only the main color pass
	// should compare fragments against the main camera's prepass.
	if options.reflections {
		context.mirror = f.render_mirror(scene, context, options)!
	}
	if options.depth_prepass {
		context.visible_depths = f.depth_prepass
	}
	f.draw_objects(scene, &context, options)
	if options.fog && scene.fog_volumes.len > 0 { f.apply_fog_volumes(scene.fog_volumes) }
}

fn (s &Scene) render_context(view View, options RenderOptions) RenderContext {
	return RenderContext{
		ambient:     s.ambient
		lights:      s.lights.map(it.prepared())
		fog:         if options.fog { s.fog } else { Fog{} }
		background:  s.background
		environment: s.environment
		eye:         view.eye
		parallel:    if view.orthographic { view.forward } else { Vec3{} }
		far:         view.far
		shadows:     options.shadows
	}
}

fn (options RenderOptions) material(m Material) Material {
	return Material{
		...m
		reflection: if options.reflections { m.reflection } else { Reflection{} }
		bump:       if options.bump_mapping { m.bump } else { BumpMap{} }
		filter:     if options.bilinear_textures { m.filter } else { .nearest }
	}
}

struct BlendedTriangle {
	depth f32
	object_index int
	triangle_index int
	triangle Triangle
}

fn (mut f Frame) draw_objects(scene &Scene, context &RenderContext, options RenderOptions) {
	if f.workers > 1 && !scene.objects.any(it.material.shader != none && !it.material.shader_thread_safe) {
		f.start_tiles(scene.objects.len)
	}
	mut blended := []BlendedTriangle{}
	ray_objects := context.ray_scene.objects
	if f.frustum_culling && ray_objects.len == 0 && f.bounds.len != scene.objects.len {
		f.bounds = []BoundsEntry{len: scene.objects.len}
	}
	for object_index, obj in scene.objects {
		material := options.material(obj.material)
		mut surface := new_surface(material, obj.id)
		if context.clip != none && material.reflection.mode == .planar && surface.reflection_strength > 0 {
			continue
		}
		if material.blended() && (context.depth_only || material.opacity <= 0) { continue }
		// Ray passes already transformed this geometry. Offscreen objects
		// stay in the ray trees, even when skipped by this particular view.
		cached := object_index < ray_objects.len && ray_objects[object_index].triangles.len > 0
		if f.frustum_culling && cached {
			if f.outside_view(ray_objects[object_index].bounds) { continue }
		} else if f.frustum_culling && ray_objects.len == 0 {
			if bounds := f.object_bounds(object_index, &obj) {
				if f.outside_view(bounds) { continue }
			}
		}
		if f.collect_stats { f.stats.object_draws++ }
		if f.tiles.enabled {
			f.tiles.surfaces[object_index] = surface
			f.tiles.object = object_index
		}
		pose := if cached { Pose{} } else { obj.pose() }
		for i in 0 .. obj.mesh.triangle_count() {
			triangle := if cached { ray_objects[object_index].triangles[i] } else { pose.triangle(obj.mesh.triangle(i)) }
			if material.blended() {
				center := (triangle.a.position + triangle.b.position + triangle.c.position).scale(1.0 / 3)
				blended << BlendedTriangle{f.view.transform(center).z, object_index, i, triangle}
				continue
			}
			surface.triangle_index = i + 1
			f.draw_surface(triangle, &surface, context)
		}
	}
	blended.sort(a.depth > b.depth)
	for item in blended {
		obj := &scene.objects[item.object_index]
		mut surface := new_surface(options.material(obj.material), obj.id)
		surface.triangle_index = item.triangle_index + 1
		if f.tiles.enabled { f.tiles.object = item.object_index }
		f.draw_surface(item.triangle, &surface, context)
	}
	if f.tiles.enabled {
		f.flush_tiles(context)
		f.tiles.enabled = false
		f.tiles.surfaces = []Surface{}
	}
}
