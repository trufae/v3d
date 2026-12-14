module main

import math
import v3d

struct Materials {
	wall  v3d.Material
	floor v3d.Material
	roof  v3d.Material
	trim  v3d.Material
	glow  v3d.Material
	gate  v3d.Material
}

enum Pattern {
	panels
	tiles
	grate
	stripes
}

fn pattern(kind Pattern) !v3d.Texture {
	width, height := 48, 32
	mut rgb := []u8{cap: width * height * 3}
	for y in 0 .. height {
		for x in 0 .. width {
			noise := ((x * 53 + y * 89 + x * y * 3) ^ (x * 13 + y)) % 16
			gray := match kind {
				.panels {
					if x == 0 || y == 0 {
						44
					} else if x == 1 || y == 1 {
						150
					} else {
						96 + 18 * (y / 16)
					}
				}
				.tiles {
					if x % 24 == 0 || y % 16 == 0 { 28 } else { 72 + 28 * ((x / 24 + y / 16) % 2) }
				}
				.grate {
					if x % 8 < 2 || y % 8 < 2 { 115 } else { 51 }
				}
				.stripes {
					if (x + 3 * y) % 24 < 12 { 155 } else { 37 }
				}
			}
			for _ in 0 .. 3 {
				rgb << u8(gray + noise)
			}
		}
	}
	return v3d.texture(width, height, rgb)
}

fn new_materials() !Materials {
	return Materials{
		wall:  v3d.Material{ texture: pattern(.panels)!, filter: .linear, unlit: true }
		floor: v3d.Material{ texture: pattern(.tiles)!, filter: .linear, unlit: true }
		roof:  v3d.Material{ texture: pattern(.grate)!, filter: .linear, unlit: true }
		trim:  v3d.Material{ color: v3d.color(0.22, 0.30, 0.34), unlit: true }
		glow:  v3d.Material{ color: v3d.color(0.55, 1.8, 1.45), unlit: true }
		gate:  v3d.Material{
			color:   v3d.color(0.9, 0.44, 0.11)
			texture: pattern(.stripes)!
			filter:  .linear
			unlit:   true
		}
	}
}

fn quad(mut triangles []v3d.Triangle, a v3d.Vec3, b v3d.Vec3, c v3d.Vec3, d v3d.Vec3, u f32, v f32) {
	n := (b - a).cross(d - a).normalized()
	va, vb := v3d.Vertex{a, n, 0, 0}, v3d.Vertex{b, n, u, 0}
	vc, vd := v3d.Vertex{c, n, u, v}, v3d.Vertex{d, n, 0, v}
	triangles << v3d.Triangle{va, vb, vc}
	triangles << v3d.Triangle{va, vc, vd}
}

fn wall(mut triangles []v3d.Triangle, room Room, side int, left f32, right f32, low f32, high f32) {
	if high <= low {
		return
	}
	quad(mut triangles, room.edge(side, left, high), room.edge(side, right, high),
		room.edge(side, right, low), room.edge(side, left, low), right - left, (high - low) / 1.2)
}

fn horizontal(room Room, height f32, material v3d.Material, tint v3d.Color) v3d.Object {
	mut triangles := []v3d.Triangle{cap: 2}
	quad(mut triangles, room.edge(0, -room_size / 2, height), room.edge(0, room_size / 2, height),
		room.edge(2, -room_size / 2, height), room.edge(2, room_size / 2, height), 3, 3)
	return v3d.Object{
		mesh:     v3d.Mesh{ triangles: triangles }
		material: v3d.Material{ ...material, color: tint }
	}
}

fn partition(rooms []Room, a int, b int, side int, materials Materials) Partition {
	room, other := rooms[a], rooms[b]
	low := math.min(room.floor, other.floor)
	high := math.max(room.ceiling, other.ceiling)
	mut walls, mut trims := []v3d.Triangle{cap: 4}, []v3d.Triangle{cap: 4}
	wall(mut walls, room, side, -room_size / 2, -half_opening, low, high)
	wall(mut walls, room, side, half_opening, room_size / 2, low, high)
	wall(mut trims, room, side, -half_opening, half_opening, low, math.max(room.floor, other.floor))
	wall(mut trims, room, side, -half_opening, half_opening, math.min(room.ceiling, other.ceiling),
		high)
	return Partition{
		a:     a
		b:     b
		wall:  v3d.Object{
			mesh:     v3d.Mesh{ triangles: walls }
			material: v3d.Material{ ...materials.wall, color: room_tint(room).mix(room_tint(other), 0.5) }
		}
		frame: v3d.Object{
			mesh:     v3d.Mesh{ triangles: trims }
			material: materials.trim
		}
	}
}

fn room_tint(room Room) v3d.Color {
	light := f32(0.44 + ((room.col * 5 + room.row * 2) % 5) * 0.115)
	return if room.kind == `X` {
		v3d.color(0.39, 0.85, 0.77)
	} else if room.col < 3 {
		v3d.color(0.90, 0.56, 0.34).scale(light)
	} else {
		v3d.color(0.38, 0.71, 0.85).scale(light)
	}
}

fn room_geometry(room Room, materials Materials) []v3d.Object {
	mut walls := []v3d.Triangle{cap: 8}
	for side, neighbor in room.neighbors {
		if neighbor < 0 {
			wall(mut walls, room, side, -room_size / 2, room_size / 2, room.floor, room.ceiling)
		}
	}
	tint := room_tint(room)
	center := room.center()
	mut objects := [
		horizontal(room, room.floor, materials.floor, tint),
		horizontal(room, room.ceiling, materials.roof, tint.scale(0.65)),
		v3d.Object{
			mesh:     v3d.Mesh{ triangles: walls }
			material: v3d.Material{ ...materials.wall, color: tint }
		},
		v3d.Object{
			mesh:      v3d.box(v3d.vec3(1.50, 0.09, 0.21))
			transform: v3d.Transform{ position: v3d.vec3(center.x, room.ceiling - 0.06, center.z) }
			material:  v3d.Material{ ...materials.glow, color: tint.scale(2.4) }
		},
	]
	if room.kind == `T` {
		objects << v3d.Object{
			mesh:      v3d.box(v3d.vec3(0.64, 0.42, 0.64))
			transform: v3d.Transform{ position: center + v3d.vec3(0, 0.21, 0) }
			material:  materials.trim
		}
	}
	return objects
}

fn relay_mesh() v3d.Mesh {
	top := v3d.vec3(0, 0.38, 0)
	bottom := v3d.vec3(0, -0.38, 0)
	ring := [v3d.vec3(0.26, 0, 0), v3d.vec3(0, 0, 0.26), v3d.vec3(-0.26, 0, 0), v3d.vec3(0, 0, -0.26)]!
	mut triangles := []v3d.Triangle{cap: 8}
	for i, a in ring {
		b := ring[(i + 1) % ring.len]
		triangles << v3d.face(top, b, a)
		triangles << v3d.face(bottom, a, b)
	}
	return v3d.Mesh{ triangles: triangles }
}
