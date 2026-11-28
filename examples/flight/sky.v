module main

import math
import v3d

fn sun_direction(plane Plane, terrain &Terrain) v3d.Vec3 {
	eye := plane.chase_camera(terrain).position
	chunk, local := rebase(plane.chunk, eye)
	mut bearing := plane.heading
	mut lowest_ridge := f32(math.max_f32)
	// Favor an open stretch of the starting horizon. The bearing stays fixed in flight.
	for offset in [f32(-0.42), 0.42, -0.6, 0.6, 0, -0.78, 0.78, -0.86, 0.86] {
		angle := plane.heading + offset
		x, z := math.sinf(angle), -math.cosf(angle)
		mut ridge := f32(0)
		for step in 1 .. 16 {
			distance := f32(step * cell_size)
			world_x := f64(chunk.x) * chunk_size + local.x + x * distance
			world_z := f64(chunk.z) * chunk_size + local.z + z * distance
			height := elevation(terrain.seed, world_x, world_z)
			ridge = math.max(ridge, (height - eye.y) / distance)
		}
		if ridge < lowest_ridge {
			lowest_ridge = ridge
			bearing = angle
		}
	}
	rise := math.min(f32(0.11), math.max(f32(0.05), lowest_ridge + 0.028))
	return v3d.vec3(math.sinf(bearing), rise, -math.cosf(bearing)).normalized()
}

fn camera_focal(camera v3d.Camera, height int) f32 {
	return f32(height) * 0.5 / math.tanf(camera.lens.fov * f32(math.pi / 360))
}

fn (mut flight Flight) paint_sun(camera v3d.Camera) {
	distance := camera.lens.far * 0.8
	center := flight.frame.project(camera.position + flight.sun.scale(distance)) or { return }
	radius := math.max(f32(1), camera_focal(camera, flight.frame.height) * 0.074 * distance / center.depth)
	halo := radius * 2.5
	left := math.max(0, int(math.floor(center.x - halo)))
	right := math.min(flight.frame.width, int(math.ceil(center.x + halo)))
	top := math.max(0, int(math.floor(center.y - halo)))
	bottom := math.min(flight.frame.height, int(math.ceil(center.y + halo)))
	gold := [u8(255), 210, 136]!
	sunlight := [u8(255), 246, 194]!
	for y in top .. bottom {
		dy := f32(y) + 0.5 - center.y
		for x in left .. right {
			dx := f32(x) + 0.5 - center.x
			d := math.sqrtf(dx * dx + dy * dy)
			if d >= halo {
				continue
			}
			if _ := flight.frame.pick(x, y) {
				continue
			}
			glow := 0.55 * smooth(1 - d / halo)
			disk := 1 - smooth(f32(math.clamp((d / radius - 0.79) / 0.26, 0, 1)))
			offset := 3 * (y * flight.frame.width + x)
			for channel in 0 .. 3 {
				at := offset + channel
				warm := mix(flight.pixels[at], gold[channel], glow)
				flight.pixels[at] = u8(mix(warm, sunlight[channel], disk))
			}
		}
	}
}
