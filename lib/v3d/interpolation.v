module v3d

import math

pub enum RotationMode {
	euler
	quaternion
}

pub enum Easing {
	linear
	smoothstep
	ease_in
	ease_out
	hold
}

fn (e Easing) apply(t f64) f64 {
	return match e {
		.linear { t }
		.smoothstep { t * t * (3 - 2 * t) }
		.ease_in { t * t }
		.ease_out { t * (2 - t) }
		.hold { 0.0 }
	}
}

// Supply one easing per outgoing key, or an empty array for linear timing.
pub fn (a Animation) with_interpolation(rotation RotationMode, easing []Easing) !Animation {
	if easing.len > 0 && easing.len != a.frames.len - 1 {
		return error('expected one easing per key interval')
	}
	return Animation{ ...a, rotation: rotation, easing: easing.clone() }
}

struct Quaternion {
	x f64
	y f64
	z f64
	w f64
}

// Match Transform's X, then Y, then Z convention.
fn quaternion(v Vec3) Quaternion {
	x, y, z := f64(v.x) * 0.5, f64(v.y) * 0.5, f64(v.z) * 0.5
	sx, cx := math.sin(x), math.cos(x)
	sy, cy := math.sin(y), math.cos(y)
	sz, cz := math.sin(z), math.cos(z)
	return Quaternion{sx * cy * cz - cx * sy * sz, cx * sy * cz + sx * cy * sz, cx * cy * sz - sx * sy * cz, cx * cy * cz + sx * sy * sz}
}

fn (q Quaternion) angles() Vec3 {
	x, y, z, w := q.x, q.y, q.z, q.w
	s := 2 / (x * x + y * y + z * z + w * w)
	pitch := s * (w * y - z * x)
	if math.abs(pitch) > 1 - 1e-12 {
		return vec3(0, if pitch > 0 { f32(math.pi / 2) } else { f32(-math.pi / 2) }, f32(2 * math.atan2(z, w)))
	}
	return vec3(f32(math.atan2(s * (w * x + y * z), 1 - s * (x * x + y * y))), f32(math.asin(pitch)), f32(math.atan2(s * (w * z + x * y), 1 - s * (y * y + z * z))))
}

fn blend_poses(a Transform, b Transform, t f64) Transform {
	if t <= 0 { return a }
	if t >= 1 { return b }
	q, r := quaternion(a.rotation), quaternion(b.rotation)
	dot := q.x * r.x + q.y * r.y + q.z * r.z + q.w * r.w
	mut u, mut v := 1 - t, t
	if math.abs(dot) < 0.9995 {
		angle := math.acos(math.abs(dot))
		u = math.sin((1 - t) * angle) / math.sin(angle)
		v = math.sin(t * angle) / math.sin(angle)
	}
	if dot < 0 { v = -v }
	rot := Quaternion{u * q.x + v * r.x, u * q.y + v * r.y, u * q.z + v * r.z, u * q.w + v * r.w}
	return transform_xyz(interpolate_vec3(a.position, b.position, t), rot.angles(), interpolate_vec3(a.effective_scale(), b.effective_scale(), t))
}

// blend samples two independent timelines and crossfades along the shortest arc.
pub fn (a &Animation) blend(other &Animation, seconds f64, other_seconds f64, weight f64) !Transform {
	if !math.is_finite(seconds) || !math.is_finite(other_seconds) || !math.is_finite(weight) || weight < 0 || weight > 1 {
		return error('invalid blend times or weight')
	}
	return blend_poses(a.sample(seconds), other.sample(other_seconds), weight)
}
