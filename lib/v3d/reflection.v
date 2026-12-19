module v3d

import math

pub enum ReflectionMode {
	environment // Sample the scene's environment map or background.
	scene       // Trace one bounce against scene geometry, then sample the environment on a miss.
	planar      // Sample the reflected camera pass for Scene.mirror.
}

pub struct Reflection {
pub:
	strength f32 // Mix factor between the lit surface and its reflection, from 0 to 1.
	mode     ReflectionMode
}

fn (r Reflection) amount() f32 {
	return if math.is_finite(r.strength) { f32(math.clamp(r.strength, 0, 1)) } else { f32(0) }
}

fn (c &RenderContext) reflect(ray Ray, mode ReflectionMode) Color {
	if mode == .scene {
		if hit := c.ray_scene.trace(ray, c.far) {
			if c.fog.opaque_at(hit.distance) { return c.fog.color }
			obj := &c.ray_scene.objects[hit.object]
			t := obj.triangles[hit.index]
			material := &obj.material
			fragment := fragment_at(t.a, t.b, t.c, hit.weights, hit.distance, obj.id)
			f := material.bump_fragment(fragment, t.bump_frame(&material.bump))
			return c.fog.apply(c.shade_local(material, &material.texture, f, ray.direction.scale(-1)), hit.distance)
		}
	}
	if c.environment.rgb.len == 0 || ray.direction.dot(ray.direction) == 0 {
		return c.background
	}
	d := ray.direction
	u := f32(0.5 + math.atan2(d.x, -d.z) / (2 * math.pi))
	v := f32(math.acos(math.clamp(d.y, -1, 1)) / math.pi)
	return c.environment.bilinear(u, v, true)
}
