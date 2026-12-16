module v3d

import math

pub struct Fragment {
pub:
	position  Vec3
	normal    Vec3
	u         f32
	v         f32
	depth     f32
	object_id u32
}

// Shader returns linear RGB before lighting, reflection and fog.
pub type Shader = fn (Fragment, Color) Color

pub struct Material {
pub:
	color      Color = Color{1, 1, 1}
	texture    Texture
	filter     TextureFilter
	bump       BumpMap
	reflection Reflection
	shader     ?Shader
	unlit      bool
	no_shadow  bool // The surface can receive lighting but does not block shadow rays.
	// alpha_test discards fragments whose texel coverage is below the threshold.
	// Zero draws every texel, which is what opaque materials want.
	alpha_test f32
	alpha_blend bool // Apply texture coverage even at full opacity.
	opacity f32 = 1
	blend_write_depth bool // Also update picking when blending.
}

// validate checks a material descriptor before applying it to an object.
pub fn (m &Material) validate() ! {
	if !math.is_finite(m.color.r) || !math.is_finite(m.color.g) || !math.is_finite(m.color.b)
		|| !math.is_finite(m.bump.strength) {
		return error('expected finite color and bump strength')
	}
	for value in [m.reflection.strength, m.alpha_test, m.opacity] {
		if !math.is_finite(value) || value < 0 || value > 1 {
			return error('expected reflection, alpha threshold and opacity in [0,1]')
		}
	}
}

fn (m &Material) blended() bool {
	return m.alpha_blend || m.opacity < 1
}

fn (m &Material) coverage(u f32, v f32) f32 {
	if m.opacity <= 0 { return 0 }
	strength := if m.opacity >= 1 { f32(1) } else { m.opacity }
	return strength * f32(m.texture.alpha_at(u, v)) / 255
}

struct RenderContext {
	ambient     Color = Color{1, 1, 1}
	lights      []Light
	fog         Fog
	background  Color
	environment Texture
	eye         Vec3
	parallel    Vec3 // Orthographic incident direction, zero for perspective.
	far         f32
	clip        ?Plane
mut:
	ray_scene      RayScene
	shadows        bool
	mirror         []Color
	depth_only     bool
	visible_depths []f32
}

struct Surface {
	material            Material
	id                  u32
	reflection_strength f32
mut:
	triangle_index int
}

fn new_surface(material Material, id u32) Surface {
	return Surface{ material: material, id: id, reflection_strength: material.reflection.amount() }
}

// cutout reports whether the fragment's texel is too transparent to draw.
fn (s &Surface) cutout(fragment Fragment) bool {
	return s.material.cutout_at(fragment.u, fragment.v)
}

fn (m &Material) cutout_at(u f32, v f32) bool {
	threshold := m.alpha_test
	if threshold <= 0 {
		return false
	}
	return f32(m.texture.alpha_at(u, v)) / 255.0 < threshold
}

fn (s &Surface) shade(context &RenderContext, fragment Fragment, tangents TangentFrame, pixel int) Color {
	material := &s.material
	f := material.bump_fragment(fragment, tangents)
	mut lit := context.shade_local(material, f)
	strength := s.reflection_strength
	if strength > 0 && material.reflection.mode == .planar && context.mirror.len > 0 {
		lit = lit.mix(context.mirror[pixel], strength)
	} else if strength > 0 {
		incident := if context.parallel != (Vec3{}) { context.parallel } else { (f.position - context.eye).normalized() }
		direction := incident - f.normal.scale(2 * incident.dot(f.normal))
		reflected := context.reflect(Ray{f.position, direction}, material.reflection.mode)
		lit = lit.mix(reflected, strength)
	}
	return context.fog.apply(lit, f.depth)
}

fn (m &Material) bump_fragment(f Fragment, tangents TangentFrame) Fragment {
	if tangents.u.dot(tangents.u) == 0 {
		return f
	}
	return Fragment{
		...f
		normal: m.bump.normal(f, tangents)
	}
}

fn (c &RenderContext) shade_local(m &Material, f Fragment) Color {
	texel := if m.filter == .linear {
		m.texture.sample_linear(f.u, f.v)
	} else {
		m.texture.sample(f.u, f.v)
	}
	mut lit := m.color.multiply(texel)
	if shader := m.shader {
		lit = shader(f, lit)
	}
	if !m.unlit {
		mut illumination := c.ambient
		for i, light in c.lights {
			contribution := light.at(f)
			if !c.shadows || contribution == Color{} || !c.light_blocked(i, light, f.position) {
				illumination = illumination + contribution
			}
		}
		lit = lit.multiply(illumination)
	}
	return lit
}
