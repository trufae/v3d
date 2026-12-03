module main

import math
import v3d

const minimap_width = 17
const minimap_height = 9
const minimap_range = f32(180)
const minimap_mid_x = minimap_width / 2
const minimap_mid_y = minimap_height / 2
const minimap_step_x = minimap_range / (minimap_mid_x - 1)
const minimap_step_z = minimap_range / (minimap_mid_y - 1)

struct MinimapTile {
	rgb   u32
	glyph u8
}

fn (flight &Flight) minimap_tile(column f32, row f32) MinimapTile {
	offset := v3d.vec3((column - minimap_mid_x) * minimap_step_x, 0,
		(row - minimap_mid_y) * minimap_step_z)
	coord, position := rebase(flight.plane.chunk, flight.plane.position + offset)
	ground := flight.terrain.ground_fragment(coord, position)
	height := ground.position.y
	if height <= 0 {
		shallows := f32(math.clamp(1 + height / 55, 0, 1))
		sea := v3d.color(0.06, 0.19, 0.35).mix(v3d.color(0.16, 0.42, 0.57), shallows)
		return MinimapTile{minimap_rgb(sea), `~`}
	}
	texture := flight.terrain_material.texture.sample_linear(ground.u, ground.v)
	rock, snow := terrain_cover(height, 1 - ground.normal.y, texture)
	land := v3d.color(0.24, 0.54, 0.33).mix(v3d.color(0.67, 0.49, 0.35), rock)
	cover := land.mix(v3d.color(0.94, 0.97, 1), snow)
	light := 0.76 + 0.24 * ground.normal.dot(v3d.vec3(-0.45, 0.77, -0.45))
	glyph := if snow >= 0.5 {
		`*`
	} else if rock >= 0.5 {
		`%`
	} else {
		`,`
	}
	return MinimapTile{minimap_rgb(cover.scale(light)), glyph}
}

fn minimap_rgb(color v3d.Color) u32 {
	return (u32(color.r * 255) << 16) | (u32(color.g * 255) << 8) | u32(color.b * 255)
}

fn (flight &Flight) minimap() []u8 {
	mut cells := []u8{len: minimap_width * minimap_height, init: ` `}
	last_row := (minimap_height - 1) * minimap_width
	for x in 0 .. minimap_width {
		border := if x == 0 || x == minimap_width - 1 { `+` } else { `-` }
		cells[x] = border
		cells[last_row + x] = border
	}
	for y in 1 .. minimap_height - 1 {
		cells[y * minimap_width] = `|`
		cells[(y + 1) * minimap_width - 1] = `|`
	}
	cells[minimap_mid_x] = `N`
	for pickup in flight.combat.pickups {
		if pickup.age < 0.7 {
			continue
		}
		if index := minimap_index(pickup.center(flight.plane.chunk) - flight.plane.position) {
			cells[index] = match pickup.kind {
				.shield { `S` }
				.gas { `G` }
				.ammo { `B` }
			}
		}
	}
	for enemy in flight.combat.enemies {
		delta := enemy.plane.location().relative_to(flight.plane.chunk) - flight.plane.position
		if index := minimap_index(delta) {
			cells[index] = `.`
		}
	}
	forward := flight.plane.forward()
	direction := if math.abs(forward.x) > math.abs(forward.z) {
		if forward.x > 0 { `>` } else { `<` }
	} else {
		if forward.z > 0 { `v` } else { `^` }
	}
	cells[minimap_mid_y * minimap_width + minimap_mid_x] = direction
	return cells
}

fn minimap_index(delta v3d.Vec3) ?int {
	if math.abs(delta.x) > minimap_range || math.abs(delta.z) > minimap_range {
		return none
	}
	mut x := int(math.round(delta.x / minimap_step_x))
	mut y := int(math.round(delta.z / minimap_step_z))
	// Keep nearby objects visible next to the player's marker.
	if x == 0 && y == 0 {
		if math.abs(delta.x) > math.abs(delta.z) {
			x = if delta.x > 0 { 1 } else { -1 }
		} else if delta.z != 0 {
			y = if delta.z > 0 { 1 } else { -1 }
		}
	}
	return (minimap_mid_y + y) * minimap_width + minimap_mid_x + x
}
