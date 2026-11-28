module main

import math
import v3d

struct Particle {
	center  v3d.Vec3
	radius  f32
	color   [3]u8
	opacity f32
}

fn (mut flight Flight) paint_airbursts(camera v3d.Camera) {
	focal := camera_focal(camera, flight.frame.height)
	for burst in flight.combat.bursts {
		origin := burst.location.relative_to(flight.plane.chunk)
		if burst.hit {
			flight.explode(origin, focal, burst.age * 2.5, 0.34)
			continue
		}
		flight.smoke(origin, focal, burst.age)
		if burst.age < 0.9 {
			flight.explode(origin, focal, burst.age, 1)
		}
	}
}

fn (mut flight Flight) paint_crash(camera v3d.Camera) {
	focal := camera_focal(camera, flight.frame.height)
	age := flight.plane.crash_age
	if flight.plane.status == .sea_crash {
		flight.splash(focal, age)
		return
	}
	flight.smoke(flight.plane.crash_at, focal, age)
	if age < 0.9 {
		flight.explode(flight.plane.crash_at, focal, age, 1)
	}
}

fn (mut flight Flight) explode(origin v3d.Vec3, focal f32, age f32, scale f32) {
	red := [u8(255), 33, 18]!
	opacity := 1 - age / 0.9
	flight.paint_particle(Particle{origin + v3d.vec3(0, (1 + age * 7) * scale, 0), (2.6 + age * 10) * scale, red, opacity * 0.95}, focal)
	for i in 0 .. 24 {
		spread := 1.3 + (5 + random_at(77, i, 2) * 15) * age
		height := 1 + (5 + random_at(77, i, 3) * 12) * age - 6 * age * age
		center := origin + crash_offset(i, spread * scale, height * scale)
		color := [u8(255), u8(42 + random_at(77, i, 4) * 94), 24]!
		flight.paint_particle(Particle{center, (0.65 + (1 - age) * 0.85) * scale, color, opacity}, focal)
	}
}

fn (mut flight Flight) smoke(origin v3d.Vec3, focal f32, age f32) {
	if age > 8 {
		return
	}
	for i in 0 .. 31 {
		// Emit puffs in succession. The older ones rise, spread and drift away.
		t := age - (0.28 + f32(i) * 0.14)
		if t < 0 || t >= 3.4 {
			continue
		}
		spread := random_at(83, i, 0) * (0.5 + t * 0.65)
		height := 1.3 + (4.5 + random_at(83, i, 1) * 2.4) * t
		center := origin + crash_offset(i, spread, height) + v3d.vec3(t * 0.7, 0, t * 0.22)
		shade := u8(5 + random_at(83, i, 2) * 15)
		color := [shade, shade, shade + 3]!
		opacity := 0.83 * math.min(t * 6 + 0.2, 1) * (1 - t / 3.4)
		flight.paint_particle(Particle{center, 1.45 + t * 1.1, color, opacity}, focal)
	}
}

fn (mut flight Flight) splash(focal f32, age f32) {
	if age >= 2.1 {
		return
	}
	origin := flight.plane.crash_at
	white := [u8(247), 251, 255]!
	for i in 0 .. 40 {
		speed := 11 + random_at(123, i, 1) * 15
		height := 0.6 + speed * age - 15 * age * age
		if height <= 0 {
			continue
		}
		spread := (0.2 + random_at(123, i, 2) * 1.3) + (3 + random_at(123, i, 3) * 9) * age
		center := origin + crash_offset(i, spread, height)
		flight.paint_particle(Particle{center, 0.45 + random_at(123, i, 4) * 0.8, white, 0.88 * (1 - age / 2.1)}, focal)
	}
	for i in 0 .. 20 {
		center := origin + crash_offset(i, 1.6 + 10 * age, 0.28)
		flight.paint_particle(Particle{center, 0.75 + age * 0.65, white, 0.8 * (1 - age / 2.1)},
			focal)
	}
}

fn crash_offset(index int, spread f32, height f32) v3d.Vec3 {
	angle := 2 * f32(math.pi) * random_at(151, index, 0)
	return v3d.vec3(math.cosf(angle) * spread, height, math.sinf(angle) * spread)
}

fn (mut flight Flight) paint_particle(particle Particle, focal f32) {
	center := flight.frame.project(particle.center) or { return }
	radius := math.max(f32(0.9), particle.radius * focal / center.depth)
	left := math.max(0, int(math.floor(center.x - radius)))
	right := math.min(flight.frame.width, int(math.ceil(center.x + radius)))
	top := math.max(0, int(math.floor(center.y - radius)))
	bottom := math.min(flight.frame.height, int(math.ceil(center.y + radius)))
	for y in top .. bottom {
		dy := (f32(y) + 0.5 - center.y) / radius
		for x in left .. right {
			dx := (f32(x) + 0.5 - center.x) / radius
			edge := 1 - dx * dx - dy * dy
			if edge <= 0 {
				continue
			}
			if hit := flight.frame.pick(x, y) {
				if hit.depth < center.depth {
					continue
				}
			}
			alpha := edge * edge * particle.opacity
			index := 3 * (y * flight.frame.width + x)
			for channel in 0 .. 3 {
				at := index + channel
				flight.pixels[at] = u8(mix(flight.pixels[at], particle.color[channel], alpha))
			}
		}
	}
}
