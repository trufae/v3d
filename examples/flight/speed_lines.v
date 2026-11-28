module main

import math
import time

fn (mut flight Flight) paint_speed_lines(now u64) {
	width, height := flight.frame.width, flight.frame.height
	// Project the flight direction so the streaks radiate out along the path.
	ahead := flight.plane.position + flight.plane.forward().scale(190)
	origin := flight.frame.project(ahead) or { return }
	for line in 0 .. 35 {
		angle := f32(2 * math.pi) * (f32(line) + random_at(19, line, 0)) / 35
		cycle := u64(220 + 240 * random_at(19, line, 1)) * u64(time.millisecond)
		offset := u64(random_at(19, line, 2) * f64(cycle))
		phase := f32((now + offset) % cycle) / f32(cycle)
		dx := math.cosf(angle) * f32(width) * 0.66
		dy := math.sinf(angle) * f32(height) * 0.66
		inner := 0.28 + phase * phase
		outer := inner + 0.09 + phase * 0.36
		length := math.max(1, int(math.max(math.abs(dx), math.abs(dy)) * (outer - inner)))
		fade := math.min(f32(1), math.min(phase * 6, (1 - phase) * 7))
		for step in 0 .. length + 1 {
			fraction := f32(step) / f32(length)
			radius := mix(inner, outer, fraction)
			x := int(origin.x + radius * dx)
			y := int(origin.y + radius * dy)
			if x < 0 || x >= width || y < 0 || y >= height {
				continue
			}
			if hit := flight.frame.pick(x, y) {
				if hit.object_id == 1 {
					continue
				}
			}
			alpha := fade * (0.24 + fraction * 0.62)
			at := 3 * (y * width + x)
			flight.pixels[at] = u8(mix(flight.pixels[at], 225, alpha))
			flight.pixels[at + 1] = u8(mix(flight.pixels[at + 1], 242, alpha))
			flight.pixels[at + 2] = u8(mix(flight.pixels[at + 2], 255, alpha))
		}
	}
}
