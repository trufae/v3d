module v3d

import math

pub enum Ease {
	linear
	smooth
	in_cubic
	out_cubic
	in_out_cubic
	out_quint
	out_back
}

// progress normalizes a time interval and applies easing. A zero length
// interval is a step. Only out_back can overshoot.
pub fn progress(time f32, start f32, end f32, ease Ease) f32 {
	if start == end { return if time < start { f32(0) } else { f32(1) } }
	t := f32(math.clamp((time - start) / (end - start), 0, 1))
	u := 1 - t
	return match ease {
		.linear { t }
		.smooth { t * t * (3 - 2 * t) }
		.in_cubic { t * t * t }
		.out_cubic { 1 - u * u * u }
		.in_out_cubic {
			if t < 0.5 { 4 * t * t * t } else { 1 - 4 * u * u * u }
		}
		.out_quint { 1 - u * u * u * u * u }
		.out_back { 1 + u * u * (1.5 - 2.5 * u) }
	}
}

pub struct Waypoint {
pub:
	time  f32
	point Vec3
}

pub struct Spline {
	keys      []Waypoint
	curvature []Vec3
}

// spline fits a natural cubic through timed waypoints, with zero second
// derivative at each end. The tridiagonal solve runs once at construction.
pub fn spline(keys []Waypoint) !Spline {
	n := keys.len
	if n < 2 { return error('a spline needs at least two waypoints') }
	for i, k in keys {
		if !math.is_finite(k.time) || !k.point.finite() || (i > 0 && k.time <= keys[i - 1].time) {
			return error('spline waypoints must be finite with increasing times')
		}
	}
	mut upper := []f32{len: n}
	mut d := []Vec3{len: n}
	for i in 1 .. n - 1 {
		a, b, c := keys[i - 1], keys[i], keys[i + 1]
		h, k := b.time - a.time, c.time - b.time
		den := 2 * (h + k) - h * upper[i - 1]
		upper[i] = k / den
		slope := (c.point - b.point).scale(1 / k) - (b.point - a.point).scale(1 / h)
		d[i] = (slope.scale(6) - d[i - 1].scale(h)).scale(1 / den)
	}
	for i := n - 2; i > 0; i-- { d[i] = d[i] - d[i + 1].scale(upper[i]) }
	return Spline{keys.clone(), d}
}

// sample clamps outside the path. Evaluation is independent of playback order.
pub fn (s &Spline) sample(time f32) Vec3 {
	if s.keys.len == 0 { return Vec3{} }
	if !math.is_finite(time) || time <= s.keys[0].time { return s.keys[0].point }
	for i in 1 .. s.keys.len {
		a, b := s.keys[i - 1], s.keys[i]
		if time > b.time { continue }
		h := b.time - a.time
		t := (time - a.time) / h
		u := 1 - t
		return a.point.lerp(b.point, t) + (s.curvature[i - 1].scale(u * u * u - u) + s.curvature[i].scale(t * t * t - t)).scale(h * h / 6)
	}
	return s.keys.last().point
}
