module main

import math
import v3d

const spawn_altitude = f32(60)
const spawn_clearance = f32(34)
const spawn_lookahead = boost_speed * 3 + 6
const spawn_behind = f32(24)
const spawn_half_width = f32(32)

fn spawn_plane(terrain &Terrain, near ChunkCoord, seed u64) Plane {
	mut best := Plane{}
	mut lowest_ridge := f32(math.max_f32)
	for dz in [0, -1, 1, -2, 2] {
		for dx in [0, -1, 1, -2, 2] {
			chunk := ChunkCoord{near.x + dx, near.z + dz}
			x := 20 + random_at(seed + 1, chunk.x, chunk.z) * (chunk_size - 40)
			z := 20 + random_at(seed + 2, chunk.x, chunk.z) * (chunk_size - 40)
			first_bearing := random_at(seed + 3, chunk.x, chunk.z) * f32(2 * math.pi)
			position := v3d.vec3(x, spawn_altitude, z)
			for bearing in 0 .. 8 {
				heading := first_bearing + f32(bearing) * f32(math.pi / 4)
				forward := v3d.vec3(math.sinf(heading), 0, -math.cosf(heading))
				ridge := terrain.spawn_ridge(chunk, position, forward)
				if ridge <= spawn_altitude - spawn_clearance {
					return Plane{ chunk: chunk, position: position, heading: heading }
				}
				if ridge < lowest_ridge {
					lowest_ridge = ridge
					best = Plane{ chunk: chunk, position: position, heading: heading }
				}
			}
		}
	}
	// In high country use the lowest corridor at an altitude above its terrain.
	height := math.min(service_ceiling - 3, lowest_ridge + spawn_clearance)
	best.position = v3d.vec3(best.position.x, height, best.position.z)
	return best
}

fn (terrain &Terrain) spawn_ridge(chunk ChunkCoord, position v3d.Vec3, forward v3d.Vec3) f32 {
	// A triangle is no higher than its tallest vertex. Include a full cell
	// diagonal around the corridor to catch every triangle that crosses it.
	margin := f32(cell_size) * f32(math.sqrt(2))
	padding := spawn_half_width + margin
	behind := position - forward.scale(spawn_behind)
	ahead := position + forward.scale(spawn_lookahead)
	min_x := int(math.floor((math.min(behind.x, ahead.x) - padding) / cell_size))
	max_x := int(math.ceil((math.max(behind.x, ahead.x) + padding) / cell_size))
	min_z := int(math.floor((math.min(behind.z, ahead.z) - padding) / cell_size))
	max_z := int(math.ceil((math.max(behind.z, ahead.z) + padding) / cell_size))
	world_x, world_z := f64(chunk.x) * chunk_size, f64(chunk.z) * chunk_size
	mut highest := f32(0)
	for z in min_z .. max_z + 1 {
		for x in min_x .. max_x + 1 {
			dx, dz := f32(x * cell_size) - position.x, f32(z * cell_size) - position.z
			along := dx * forward.x + dz * forward.z
			across := dx * forward.z - dz * forward.x
			if along >= -spawn_behind - margin && along <= spawn_lookahead + margin
				&& math.abs(across) <= padding {
				highest = math.max(highest, elevation(terrain.seed, world_x + x * cell_size,
					world_z + z * cell_size))
			}
		}
	}
	return highest
}
