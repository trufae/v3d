module main

import math
import v3d

const minimap_width = 17
const minimap_height = 9
const minimap_range = f32(180)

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
	mid_x, mid_y := minimap_width / 2, minimap_height / 2
	cells[mid_x] = `N`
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
	cells[mid_y * minimap_width + mid_x] = direction
	return cells
}

fn minimap_index(delta v3d.Vec3) ?int {
	if math.abs(delta.x) > minimap_range || math.abs(delta.z) > minimap_range {
		return none
	}
	mid_x, mid_y := minimap_width / 2, minimap_height / 2
	mut x := int(math.round(delta.x / minimap_range * (mid_x - 1)))
	mut y := int(math.round(delta.z / minimap_range * (mid_y - 1)))
	// Keep nearby objects visible next to the player's marker.
	if x == 0 && y == 0 {
		if math.abs(delta.x) > math.abs(delta.z) {
			x = if delta.x > 0 { 1 } else { -1 }
		} else if delta.z != 0 {
			y = if delta.z > 0 { 1 } else { -1 }
		}
	}
	return (mid_y + y) * minimap_width + mid_x + x
}

fn (mut flight Flight) write_minimap() {
	if flight.rows < minimap_height || flight.columns < minimap_width + 18 {
		return
	}
	cells := flight.minimap()
	column := flight.columns - minimap_width + 1
	for row in 0 .. minimap_height {
		flight.terminal.set_cursor_position(column, row + 2)
		flight.terminal.write(cells[row * minimap_width..(row + 1) * minimap_width].bytestr())
	}
}
