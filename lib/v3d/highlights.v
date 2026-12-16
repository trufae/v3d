module v3d

import math

pub fn (l &Light) validate() ! {
	if !math.is_finite(l.intensity) || l.intensity < 0 || !math.is_finite(l.color.r) || !math.is_finite(l.color.g) || !math.is_finite(l.color.b) {
		return error('invalid light color or intensity')
	}
	if l.kind != .point && (!l.direction.finite() || l.direction.normalized() == (Vec3{})) {
		return error('invalid light direction')
	}
	if l.kind != .directional && (!l.position.finite() || !math.is_finite(l.range) || l.range <= 0 || !math.is_finite(l.attenuation) || l.attenuation < 0) {
		return error('invalid position, range or attenuation')
	}
	if l.kind == .spot && (!math.is_finite(l.inner_angle) || !math.is_finite(l.outer_angle) || l.inner_angle < 0 || l.outer_angle <= 0 || l.outer_angle < l.inner_angle || l.outer_angle > f32(math.pi / 2)) {
		return error('expected spotlight half-angles 0 <= inner <= outer <= pi/2 with positive outer angle')
	}
}

fn (m &Material) highlight(light &Light, f Fragment, view Vec3) f32 {
	direction := if light.kind == .directional {
		light.direction
	} else {
		(light.position - f.position).normalized()
	}
	halfway := (direction + view).normalized()
	cosine := math.clamp(f.normal.dot(halfway), f32(0), f32(1))
	roughness := math.clamp(m.roughness, f32(0.04), f32(1))
	exponent := 2 / (roughness * roughness)
	return m.specular * f32(math.pow(cosine, exponent))
}
