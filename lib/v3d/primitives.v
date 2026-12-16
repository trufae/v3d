module v3d

import math

pub struct Stroke {
pub:
	color     Color = Color{1, 1, 1}
	object_id u32
	additive  bool
}

// draw_line draws a depth-tested segment with a screen-space width in pixels.
pub fn (mut f Frame) draw_line(start Vec3, end Vec3, width f32, stroke Stroke) {
	if f.collect_stats { f.stats.draw_calls++ }
	if f.width == 0 || !math.is_finite(width) || width <= 0 {
		return
	}
	a, b := f.view.transform(start), f.view.transform(end)
	if !a.finite() || !b.finite() {
		return
	}
	clipped := clip_segment(f.planes, a, b) or { return }
	p := f.view.screen(clipped[0]) or { return }
	q := f.view.screen(clipped[1]) or { return }
	dx, dy := q.x - p.x, q.y - p.y
	steps := math.max(1, int(math.ceil(math.max(math.abs(dx), math.abs(dy)))))
	radius := int(math.min(width * 0.5, max_line_radius))
	for i in 0 .. steps + 1 {
		t := f32(i) / steps
		x := pixel_coord(p.x + dx * t, f.width)
		y := pixel_coord(p.y + dy * t, f.height)
		z := if f.view.orthographic { (1-t)*p.depth + t*q.depth } else { 1 / ((1 - t) / p.depth + t / q.depth) }
		for sy in -radius .. radius + 1 {
			for sx in -radius .. radius + 1 {
				f.write_pixel(x + sx, y + sy, z, stroke.color, stroke)
			}
		}
	}
}

// draw_point draws a depth-tested point. Radius is in pixels and zero draws one pixel.
pub fn (mut f Frame) draw_point(point Vec3, radius f32, stroke Stroke) {
	if f.collect_stats { f.stats.draw_calls++ }
	if !math.is_finite(radius) || radius < 0 {
		return
	}
	p := f.project(point) or { return }
	r := math.min(radius, f32(max_point_radius))
	if p.x < -r || p.x >= f.width + r || p.y < -r || p.y >= f.height + r {
		return
	}
	x, y := int(math.floor(p.x)), int(math.floor(p.y))
	if r == 0 {
		f.write_pixel(x, y, p.depth, stroke.color, stroke)
		return
	}
	extent := int(math.ceil(r))
	// Particles generally share a radius. Cache one quadrant of the
	// Gaussian footprint, including its center, up to the point radius limit.
	if f.point_radius != r {
		f.point_radius = r
		spread := math.max(f32(0.3), r * r)
		for dy in 0 .. extent + 1 {
			for dx in 0 .. extent + 1 {
				f.point_weights[dy * point_stride + dx] = f32(math.exp(-f64(dx * dx + dy * dy) / spread))
			}
		}
	}
	for dy in -extent .. extent + 1 {
		for dx in -extent .. extent + 1 {
			weight := f.point_weights[math.abs(dy) * point_stride + math.abs(dx)]
			f.write_pixel(x + dx, y + dy, p.depth, stroke.color.scale(weight), stroke)
		}
	}
}

fn pixel_coord(value f32, limit int) int {
	return math.max(0, math.min(int(math.floor(value)), limit - 1))
}
