module main

import math
import v3d

const deck = [
	'..T..T..',
	'CCC.CCC.',
	'C.C.C.C.',
	'CCCCCCC.',
	'..C.C...',
	'.CCCCCC.',
	'.C.C.C..',
	'.C.S.T..',
	'...X....',
]
const room_size = f32(4)
const half_opening = f32(1.16)
const eye_height = f32(1.42)
const player_radius = f32(0.20)
const edge_x = [0, 1, 0, -1]!
const edge_z = [-1, 0, 1, 0]!

struct Room {
	col     int
	row     int
	kind    u8
	floor   f32
	ceiling f32
mut:
	neighbors [4]int = [-1, -1, -1, -1]!
	objects   []v3d.Object
}

struct Gate {
	a       int
	b       int
	side    int
	center  v3d.Vec3
	height  f32
	barrier v3d.Object
	exit    bool
mut:
	open f32
}

struct Relay {
	room   int
	center v3d.Vec3
	object v3d.Object
mut:
	collected bool
}

struct Partition {
	a     int
	b     int
	wall  v3d.Object
	frame v3d.Object
}

struct Level {
mut:
	rooms      []Room
	grid       []int = []int{len: deck.len * deck[0].len, init: -1}
	partitions []Partition
	gates      []Gate
	relays     []Relay
	start      int
	exit       int
}

fn new_level() !Level {
	materials := new_materials()!
	mut level := Level{}
	for row, line in deck {
		for col, kind in line {
			if kind == `.` {
				continue
			}
			id := level.rooms.len
			floor := f32((col + 2 * row) % 4) * 0.13
			level.grid[row * line.len + col] = id
			level.rooms << Room{
				col:     col
				row:     row
				kind:    kind
				floor:   floor
				ceiling: floor + 2.85 + f32((col * 2 + row) % 3) * 0.40
			}
			if kind == `S` { level.start = id }
			if kind == `X` { level.exit = id }
		}
	}
	for i, mut room in level.rooms {
		for side in 0 .. 4 {
			room.neighbors[side] = level.cell(room.col + edge_x[side], room.row + edge_z[side])
		}
		room.objects = room_geometry(room, materials)
		for side, neighbor in room.neighbors {
			if neighbor > i {
				level.partitions << partition(level.rooms, i, neighbor, side, materials)
			}
		}
		if room.kind == `T` {
			center := room.center() + v3d.vec3(0, 0.84, 0)
			level.relays << Relay{
				room:   i
				center: center
				object: v3d.Object{
					mesh:     relay_mesh()
					material: materials.glow
				}
			}
		}
	}
	level.gates << new_gate(level.rooms, level.start, 0, false, materials.gate)
	level.gates << new_gate(level.rooms, level.exit, 0, true, materials.gate)
	return level
}

fn (level &Level) cell(col int, row int) int {
	if col < 0 || col >= deck[0].len || row < 0 || row >= deck.len {
		return -1
	}
	return level.grid[row * deck[0].len + col]
}

fn (level &Level) room_at(point v3d.Vec3) int {
	return level.cell(int(math.floor(point.x / room_size)), int(math.floor(point.z / room_size)))
}

fn (room Room) center() v3d.Vec3 {
	return v3d.vec3((f32(room.col) + 0.5) * room_size, room.floor, (f32(room.row) + 0.5) * room_size)
}

// The side follows the room perimeter. The offset is measured from its midpoint.
fn (room Room) edge(side int, offset f32, height f32) v3d.Vec3 {
	c := room.center()
	return v3d.vec3(c.x + f32(edge_x[side]) * room_size / 2 - f32(edge_z[side]) * offset,
		height, c.z + f32(edge_z[side]) * room_size / 2 + f32(edge_x[side]) * offset)
}

fn new_gate(rooms []Room, a int, side int, exit bool, material v3d.Material) Gate {
	room := rooms[a]
	b := room.neighbors[side]
	low := math.max(room.floor, rooms[b].floor)
	high := math.min(room.ceiling, rooms[b].ceiling)
	height := high - low
	center := room.edge(side, 0, low + height / 2)
	return Gate{
		a:       a
		b:       b
		side:    side
		center:  center
		height:  height
		exit:    exit
		barrier: v3d.Object{
			mesh:      v3d.box(v3d.vec3(2 * half_opening, height, 0.12))
			material:  material
			transform: v3d.Transform{ position: center }
		}
	}
}

fn horizontal_distance(a v3d.Vec3, b v3d.Vec3) f32 {
	x, z := a.x - b.x, a.z - b.z
	return math.sqrtf(x * x + z * z)
}

fn (level &Level) fits(point v3d.Vec3) bool {
	index := level.room_at(point)
	if index < 0 {
		return false
	}
	room := level.rooms[index]
	for side, neighbor in room.neighbors {
		offset := point - room.edge(side, 0, point.y)
		normal := offset.x * edge_x[side] + offset.z * edge_z[side]
		if normal <= -player_radius {
			continue
		}
		tangent := offset.z * edge_x[side] - offset.x * edge_z[side]
		if neighbor < 0 || math.abs(tangent) + player_radius > half_opening {
			return false
		}
	}
	for gate in level.gates {
		if index !in [gate.a, gate.b] || gate.height * gate.open >= eye_height + 0.20 {
			continue
		}
		delta := point - gate.center
		distance := delta.x * edge_x[gate.side] + delta.z * edge_z[gate.side]
		if math.abs(distance) < player_radius + 0.06 {
			return false
		}
	}
	return true
}
