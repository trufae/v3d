module v3d

import math

pub struct Vec3 {
pub:
	x f32
	y f32
	z f32
}

pub fn vec3(x f32, y f32, z f32) Vec3 {
	return Vec3{x, y, z}
}

pub fn (a Vec3) + (b Vec3) Vec3 {
	return vec3(a.x + b.x, a.y + b.y, a.z + b.z)
}

pub fn (a Vec3) - (b Vec3) Vec3 {
	return vec3(a.x - b.x, a.y - b.y, a.z - b.z)
}

pub fn (a Vec3) scale(factor f32) Vec3 {
	return vec3(a.x * factor, a.y * factor, a.z * factor)
}

pub fn (a Vec3) dot(b Vec3) f32 {
	return a.x * b.x + a.y * b.y + a.z * b.z
}

pub fn (a Vec3) cross(b Vec3) Vec3 {
	return vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

pub fn (a Vec3) length() f32 {
	return math.sqrtf(a.dot(a))
}

pub fn (a Vec3) normalized() Vec3 {
	length := a.length()
	if length > 0 && math.is_finite(length) {
		return a.scale(1 / length)
	}
	return Vec3{}
}

pub fn (a Vec3) lerp(b Vec3, t f32) Vec3 {
	return a + (b - a).scale(t)
}

fn (a Vec3) finite() bool {
	return math.is_finite(a.x) && math.is_finite(a.y) && math.is_finite(a.z)
}

fn (a Vec3) abs() Vec3 {
	return vec3(math.abs(a.x), math.abs(a.y), math.abs(a.z))
}

fn (a Vec3) min(b Vec3) Vec3 {
	return vec3(math.min(a.x, b.x), math.min(a.y, b.y), math.min(a.z, b.z))
}

fn (a Vec3) max(b Vec3) Vec3 {
	return vec3(math.max(a.x, b.x), math.max(a.y, b.y), math.max(a.z, b.z))
}
