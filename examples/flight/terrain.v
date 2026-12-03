module main

import math
import v3d

const cells_per_chunk = 8
const cell_size = 24
const chunk_size = cells_per_chunk * cell_size
const chunk_radius = 2
const cache_width = chunk_radius * 2 + 1
const view_distance = f32(370)

struct ChunkCoord {
	x i64
	z i64
}

struct Chunk {
	coord  ChunkCoord
	loaded bool
	mesh   v3d.Mesh
	clouds []Cloud
}

struct Terrain {
	seed u64
mut:
	chunks []Chunk = []Chunk{len: cache_width * cache_width}
}

fn (coord ChunkCoord) offset(origin ChunkCoord) v3d.Vec3 {
	return v3d.vec3(f32(coord.x - origin.x) * chunk_size, 0, f32(coord.z - origin.z) * chunk_size)
}

fn (coord ChunkCoord) cache_slot() int {
	column := (coord.x % cache_width + cache_width) % cache_width
	row := (coord.z % cache_width + cache_width) % cache_width
	return int(row * cache_width + column)
}

// Each moving window of chunks maps one-to-one onto the cache slots.
fn (mut terrain Terrain) stream(origin ChunkCoord) {
	for z in origin.z - chunk_radius .. origin.z + chunk_radius + 1 {
		for x in origin.x - chunk_radius .. origin.x + chunk_radius + 1 {
			coord := ChunkCoord{x, z}
			slot := coord.cache_slot()
			if !terrain.chunks[slot].loaded || terrain.chunks[slot].coord != coord {
				terrain.chunks[slot] = make_chunk(terrain.seed, coord)
			}
		}
	}
}

fn make_chunk(seed u64, coord ChunkCoord) Chunk {
	stride := cells_per_chunk + 1
	mut vertices := []v3d.Vertex{cap: stride * stride}
	for row in 0 .. stride {
		for column in 0 .. stride {
			x, z := column * cell_size, row * cell_size
			world_x, world_z := f64(coord.x) * chunk_size + x, f64(coord.z) * chunk_size + z
			height := elevation(seed, world_x, world_z)
			// Sample either side of the vertex so adjacent chunks share a normal.
			dx := elevation(seed, world_x - 8, world_z) - elevation(seed, world_x + 8, world_z)
			dz := elevation(seed, world_x, world_z - 8) - elevation(seed, world_x, world_z + 8)
			normal := v3d.vec3(dx, 16, dz).normalized()
			vertices << v3d.Vertex{v3d.vec3(x, height, z), normal, x / f32(96), z / f32(96)}
		}
	}
	mut triangles := []v3d.Triangle{cap: cells_per_chunk * cells_per_chunk * 2}
	for row in 0 .. cells_per_chunk {
		for column in 0 .. cells_per_chunk {
			i := row * stride + column
			a, b := vertices[i], vertices[i + 1]
			c, d := vertices[i + stride], vertices[i + stride + 1]
			triangles << v3d.Triangle{a, c, b}
			triangles << v3d.Triangle{b, c, d}
		}
	}
	return Chunk{
		coord:  coord
		loaded: true
		mesh:   v3d.Mesh{ triangles: triangles }
		clouds: make_clouds(seed, coord)
	}
}

fn (terrain &Terrain) ground_at(coord ChunkCoord, position v3d.Vec3) f32 {
	cell_x, cell_z := int(position.x) / cell_size, int(position.z) / cell_size
	x := f64(coord.x) * chunk_size + cell_x * cell_size
	z := f64(coord.z) * chunk_size + cell_z * cell_size
	u := position.x / cell_size - f32(cell_x)
	v := position.z / cell_size - f32(cell_z)
	b := elevation(terrain.seed, x + cell_size, z)
	c := elevation(terrain.seed, x, z + cell_size)
	// Use the same diagonal as the two rendered triangles.
	if u + v <= 1 {
		a := elevation(terrain.seed, x, z)
		return a + (b - a) * u + (c - a) * v
	}
	d := elevation(terrain.seed, x + cell_size, z + cell_size)
	return d + (c - d) * (1 - u) + (b - d) * (1 - v)
}

// Sample the rendered height and smooth normal in a resident chunk.
fn (terrain &Terrain) ground_fragment(coord ChunkCoord, position v3d.Vec3) v3d.Fragment {
	cell_x := math.min(int(position.x) / cell_size, cells_per_chunk - 1)
	cell_z := math.min(int(position.z) / cell_size, cells_per_chunk - 1)
	u := position.x / cell_size - f32(cell_x)
	v := position.z / cell_size - f32(cell_z)
	triangles := terrain.chunks[coord.cache_slot()].mesh.triangles
	index := (cell_z * cells_per_chunk + cell_x) * 2
	triangle, a, b, c := if u + v <= 1 {
		triangles[index], 1 - u - v, v, u
	} else {
		triangles[index + 1], 1 - v, 1 - u, u + v - 1
	}
	return v3d.Fragment{
		position: triangle.a.position.scale(a) + triangle.b.position.scale(b) + triangle.c.position.scale(c)
		normal:   (triangle.a.normal.scale(a) + triangle.b.normal.scale(b) + triangle.c.normal.scale(c)).normalized()
		u:        triangle.a.u * a + triangle.b.u * b + triangle.c.u * c
		v:        triangle.a.v * a + triangle.b.v * b + triangle.c.v * c
	}
}

fn elevation(seed u64, x f64, z f64) f32 {
	land := 2 * value_noise(seed, x / 310, z / 310, 0) - 1
	hills := 2 * value_noise(seed + 1, x / 138, z / 138, 0) - 1
	detail := 2 * value_noise(seed + 2, x / 51, z / 51, 0) - 1
	peaks := math.max(f32(0), land * 0.78 + hills * 0.6)
	return land * 83 + hills * 54 + detail * 17 + peaks * peaks * 92 - 18
}

// Smoothly interpolate the seeded random values at the four grid corners.
// Periodic noise lets the small material texture wrap cleanly.
fn value_noise(seed u64, x f64, z f64, period i64) f32 {
	ix, iz := i64(math.floor(x)), i64(math.floor(z))
	u, v := smooth(f32(x - f64(ix))), smooth(f32(z - f64(iz)))
	mut x0, mut x1, mut z0, mut z1 := ix, ix + 1, iz, iz + 1
	if period > 0 {
		x0, x1, z0, z1 = ix % period, (ix + 1) % period, iz % period, (iz + 1) % period
	}
	a := mix(random_at(seed, x0, z0), random_at(seed, x1, z0), u)
	b := mix(random_at(seed, x0, z1), random_at(seed, x1, z1), u)
	return mix(a, b, v)
}

fn random_at(seed u64, x i64, z i64) f32 {
	// Hash the coordinates instead of advancing an RNG. Returning to a chunk
	// reproduces its landscape regardless of the route taken to get there.
	mut n := seed ^ (u64(x) * 0x9e3779b97f4a7c15) ^ (u64(z) * 0xd1b54a32d192ed03)
	n = (n ^ (n >> 30)) * 0xbf58476d1ce4e5b9
	n = (n ^ (n >> 27)) * 0x94d049bb133111eb
	n ^= n >> 31
	return f32(n >> 40) / 16777216
}

fn smooth(t f32) f32 {
	return t * t * (3 - 2 * t)
}

fn mix(a f32, b f32, t f32) f32 {
	return a + (b - a) * t
}

fn terrain_texture(seed u64) !v3d.Texture {
	size := 128
	mut rgb := []u8{cap: size * size * 3}
	for z in 0 .. size {
		for x in 0 .. size {
			grain := random_at(seed, x, z)
			forest := value_noise(seed + 1, x / 16.0, z / 16.0, 8)
			rock := value_noise(seed + 2, x / 8.0, z / 4.0, 16)
			snow := value_noise(seed + 3, x / 8.0, z / 8.0, 16)
			rgb << u8(255 * mix(forest, grain, 0.23))
			rgb << u8(255 * mix(rock, grain, 0.3))
			rgb << u8(255 * mix(snow, grain, 0.25))
		}
	}
	return v3d.texture(size, size, rgb)
}

fn shade_terrain(fragment v3d.Fragment, texture v3d.Color) v3d.Color {
	forest := v3d.color(0.025, 0.17, 0.055).mix(v3d.color(0.14, 0.32, 0.085), texture.r)
	rock := v3d.color(0.22, 0.115, 0.064).mix(v3d.color(0.48, 0.30, 0.18), texture.g)
	snow := v3d.color(0.54, 0.67, 0.79).mix(v3d.color(0.94, 0.96, 1.0), texture.b)
	rock_cover, snow_cover := terrain_cover(fragment.position.y, 1 - fragment.normal.y, texture)
	return forest.mix(rock, rock_cover).mix(snow, snow_cover)
}

fn terrain_cover(height f32, slope f32, texture v3d.Color) (f32, f32) {
	rock_cover := smooth(f32(math.clamp((height - 46 + texture.g * 18 + slope * 66) / 38, 0, 1)))
	snow_cover := smooth(f32(math.clamp((height - 94 + texture.b * 13 - slope * 38) / 25, 0, 1)))
	return rock_cover, snow_cover
}

fn sea_mesh() v3d.Mesh {
	// Local coordinates cover the same square as all the resident chunks.
	lo := -chunk_radius * chunk_size
	hi := (chunk_radius + 1) * chunk_size
	normal := v3d.vec3(0, 1, 0)
	a := v3d.Vertex{v3d.vec3(lo, 0, lo), normal, lo / f32(96), lo / f32(96)}
	b := v3d.Vertex{v3d.vec3(hi, 0, lo), normal, hi / f32(96), lo / f32(96)}
	c := v3d.Vertex{v3d.vec3(lo, 0, hi), normal, lo / f32(96), hi / f32(96)}
	d := v3d.Vertex{v3d.vec3(hi, 0, hi), normal, hi / f32(96), hi / f32(96)}
	return v3d.Mesh{ triangles: [v3d.Triangle{a, c, b}, v3d.Triangle{b, c, d}] }
}

fn shade_sea(_ v3d.Fragment, texture v3d.Color) v3d.Color {
	waves := smooth(f32(math.clamp((texture.g - 0.24) / 0.53, 0, 1)))
	return v3d.color(0.012, 0.065, 0.16).mix(v3d.color(0.042, 0.24, 0.42), waves)
}
