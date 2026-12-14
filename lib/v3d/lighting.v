module v3d

import math

pub enum LightKind {
	directional
	point
}

pub struct Light {
pub:
	kind      LightKind
	color     Color = Color{1, 1, 1}
	intensity f32   = 1
	direction Vec3  = Vec3{0, 1, 0} // Direction from the scene toward the source.
	position  Vec3
	range     f32 = 10 // Point lights fade to zero at this world-space distance.
}

fn (l Light) prepared() Light {
	if l.kind == .directional {
		return Light{ ...l, direction: l.direction.normalized() }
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

fn (l Light) at(f Fragment) Color {
	if l.intensity <= 0 {
		return Color{}
	}
	mut direction := l.direction
	mut strength := l.intensity
	if l.kind == .point {
		offset := l.position - f.position
		distance := offset.length()
		if distance == 0 || distance >= l.range {
			return Color{}
		}
		direction = offset.scale(1 / distance)
		falloff := 1 - distance / l.range
		strength *= falloff * falloff
	}
	return l.color.scale(strength * math.max(f32(0), f.normal.dot(direction)))
}

pub struct Fog {
pub:
	color   Color
	density f32 // Zero disables fog. Exponential-squared falloff uses view depth.
}

pub fn (fog Fog) apply(source Color, depth f32) Color {
	if fog.density <= 0 {
		return source
	}
	distance := f64(depth) * fog.density
	return source.mix(fog.color, f32(1 - math.exp(-distance * distance)))
}
