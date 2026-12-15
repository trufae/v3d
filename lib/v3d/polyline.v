module v3d

import math

pub struct Polyline {
	points    []Vec3
	distances []f32
pub:
	length f32
}

// polyline parameterizes a path by distance. Repeated corners are skipped.
pub fn polyline(points []Vec3) !Polyline {
	mut vertices := []Vec3{cap: points.len}
	mut distances := []f32{cap: points.len}
	mut length := f32(0)
	for p in points {
		if !p.finite() { return error('non-finite path vertex') }
		if vertices.len > 0 {
			next := length + (p - vertices.last()).length()
			if !math.is_finite(next) { return error('non-finite path length') }
			if next == length { continue }
			length = next
		}
		vertices << p
		distances << length
	}
	if length == 0 { return error('a polyline needs at least two distinct points') }
	return Polyline{vertices, distances, length}
}

// sample follows the path at constant speed for a fraction from zero to one.
pub fn (path &Polyline) sample(fraction f32) Vec3 {
	if path.points.len == 0 { return Vec3{} }
	if fraction <= 0 || !math.is_finite(fraction) { return path.points[0] }
	d := fraction * path.length
	for i in 1 .. path.points.len {
		if d <= path.distances[i] {
			start := path.distances[i - 1]
			return path.points[i - 1].lerp(path.points[i], (d - start) / (path.distances[i] - start))
		}
	}
	return path.points.last()
}

// draw_polyline draws a prefix of a path, including every corner it passes.
pub fn (mut f Frame) draw_polyline(path &Polyline, fraction f32, width f32, stroke Stroke) {
	if fraction <= 0 || !math.is_finite(fraction) { return }
	d := fraction * path.length
	for i in 1 .. path.points.len {
		if d < path.distances[i] {
			f.draw_line(path.points[i - 1], path.sample(fraction), width, stroke)
			break
		}
		f.draw_line(path.points[i - 1], path.points[i], width, stroke)
		if d == path.distances[i] { break }
	}
}
