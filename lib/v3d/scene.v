module v3d

pub struct Object {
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
pub mut:
	objects     []Object
	lights      []Light
	ambient     Color = Color{0.25, 0.25, 0.25}
	background  Color
	environment Texture // Equirectangular reflection map.
	mirror      ?MirrorPlane
	fog         Fog
}

// render builds one complete frame with the selected camera.
pub fn (mut f Frame) render(scene &Scene, camera Camera, options PostProcess) ! {
	f.begin(camera, scene.background)!
	mirror := f.render_mirror(scene)!
	context := RenderContext{
		...scene.render_context(f.view)
		ray_scene: build_ray_scene(scene)
		mirror:    mirror
	}
	f.draw_objects(scene, &context)
	f.finish(options)
}

fn (s &Scene) render_context(view View) RenderContext {
	return RenderContext{
		ambient:     s.ambient
		lights:      s.lights
		fog:         s.fog
		background:  s.background
		environment: s.environment
		eye:         view.eye
		far:         view.far
	}
}

fn (mut f Frame) draw_objects(scene &Scene, context &RenderContext) {
	for obj in scene.objects {
		if context.clip != none && obj.material.reflection.mode == .planar
			&& obj.material.reflection.amount() > 0 {
			continue
		}
		pose := obj.transform.pose()
		surface := Surface{
			material: obj.material
			id:       obj.id
		}
		for triangle in obj.mesh.triangles {
			f.draw_surface(pose.triangle(triangle), &surface, context)
		}
	}
}
