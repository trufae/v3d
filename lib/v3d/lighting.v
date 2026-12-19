module v3d

import math

pub enum LightKind {
	directional
	point
	spot
}

pub struct Light {
	inner_cos f32
	outer_cos f32
pub:
	kind        LightKind
	color       Color = Color{1, 1, 1}
	intensity   f32   = 1
	direction   Vec3  = Vec3{0, 1, 0} // Toward directional sources, away from spot sources.
	position    Vec3
	range       f32 = 10
	attenuation f32 = 2   // Exponent of the remaining range fraction.
	inner_angle f32 = 0.3 // Spotlight cone half-angles in radians.
	outer_angle f32 = 0.5
}

fn (l Light) prepared() Light {
	if l.kind == .directional {
		return Light{ ...l, direction: l.direction.normalized() }
	}
	if l.kind == .spot {
		return Light{ ...l, direction: l.direction.normalized(), inner_cos: math.cosf(l.inner_angle), outer_cos: math.cosf(l.outer_angle) }
	}
	return l
}

// reaches reports whether the light's influence can enter a world-space box.
pub fn (l Light) reaches(bounds Aabb) bool {
	if l.intensity <= 0 {
		return false
	}
	if l.kind == .directional {
		return true
	}
	if l.range <= 0 {
		return false
	}
	delta := l.position - l.position.max(bounds.min).min(bounds.max)
	return delta.dot(delta) <= l.range * l.range
}

fn (l &Light) at(f Fragment) Color {
	if l.intensity <= 0 {
		return Color{}
	}
	mut direction := l.direction
	mut strength := l.intensity
	if l.kind != .directional {
		offset := l.position - f.position
		distance := offset.length()
		if distance == 0 || distance >= l.range {
			return Color{}
		}
		direction = offset.scale(1 / distance)
		falloff := 1 - distance / l.range
		strength *= if l.attenuation == 2 {
			falloff * falloff
		} else {
			f32(math.pow(falloff, positive(l.attenuation)))
		}
		if l.kind == .spot {
			cosine := -direction.dot(l.direction)
			if cosine < l.outer_cos { return Color{} }
			if cosine < l.inner_cos {
				t := (cosine - l.outer_cos) / (l.inner_cos - l.outer_cos)
				strength *= t * t * (3 - 2 * t)
			}
		}
	}
	return l.color.scale(strength * math.max(f32(0), f.normal.dot(direction)))
}

pub struct Fog {
pub:
	color   Color
	density f32 // Zero disables fog. Exponential-squared falloff uses view depth.
}

// The f32 mix factor in apply rounds to 1 when exp(-distance²) <= 2^-25.
// Even very bright HDR sources have zero weight beyond this point.
const opaque_fog_distance = math.sqrt(25 * math.ln2)

@[inline]
fn (fog Fog) opaque_at(depth f32) bool {
	return f64(depth) * fog.density >= opaque_fog_distance
}

pub fn (fog Fog) apply(source Color, depth f32) Color {
	if fog.density <= 0 {
		return source
	}
	distance := f64(depth) * fog.density
	return source.mix(fog.color, f32(1 - math.exp(-distance * distance)))
}
