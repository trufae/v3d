module main

import v3d
import math

const max_scene_lights = 4

fn (renderer &DoomRenderer) scene_lights(frustum &v3d.Frustum) []v3d.Light {
	if !renderer.settings.lights {
		return []
	}
	eye := renderer.camera.position
	mut lights := []v3d.Light{cap: max_scene_lights}
	// Offset the fill from the eye so nearby props cast visible shadows.
	lights << v3d.Light{
		kind:      .point
		position:  eye + renderer.camera.right().scale(0.42) + v3d.vec3(0, 0.22, 0)
		color:     v3d.color(0.78, 0.87, 1)
		range:     10.5
		intensity: 1.9
	}
	if renderer.player_sprites[1].name != '' {
		lights << v3d.Light{
			kind:      .point
			position:  eye + renderer.camera.forward().scale(0.18)
			color:     v3d.color(1, 0.66, 0.3)
			range:     11
			intensity: 3.5
		}
	}
	mut fixtures := []v3d.Light{}
	for thing in renderer.things {
		light := thing_light(&thing) or { continue }
		if light_in_view(&light, frustum) {
			fixtures << light
		}
	}
	for i, sector in renderer.level.sectors {
		for light in renderer.geometry.meshes[i].lights {
			if light_in_view(&light, frustum) {
				fixtures << light
			}
		}
		if sector.ceilpic.starts_with('TLITE') {
			light := renderer.ceiling_light(i, sector.ceilpic) or { continue }
			if light_in_view(&light, frustum) {
				fixtures << light
			}
		}
		if liquid_flat(sector.floorpic) {
			light := renderer.pool_light(i) or { continue }
			if light_in_view(&light, frustum) {
				fixtures << light
			}
		}
	}
	fixtures.sort_with_compare(fn [eye] (a &v3d.Light, b &v3d.Light) int {
		delta_a := a.position - eye
		delta_b := b.position - eye
		// Prefer a source that can light more of the view over a nearer, dimmer one.
		difference := (4 + delta_a.dot(delta_a)) / (a.range * a.intensity) -
			(4 + delta_b.dot(delta_b)) / (b.range * b.intensity)
		return if difference < 0 {
			-1
		} else if difference > 0 {
			1
		} else {
			0
		}
	})
	for light in fixtures {
		if lights.len == max_scene_lights {
			break
		}
		// Adjacent panels of the same color form one source at this resolution.
		if lights.any(it.color == light.color && (it.position - light.position).length() < 1.6) {
			continue
		}
		lights << light
	}
	return lights
}

fn is_light_panel(name string) bool {
	return name.starts_with('LITE') || name.starts_with('TLITE')
}

fn wall_light(name string, triangle v3d.Triangle, level int) v3d.Light {
	// Opposite corners of the wall quad and a small offset into the room.
	center := (triangle.a.position + triangle.b.position).scale(0.5)
	tint := if name == 'LITE3' { v3d.color(1, 0.73, 0.38) } else { v3d.color(0.64, 0.82, 1) }
	return v3d.Light{
		kind:      .point
		position:  center + triangle.a.normal.scale(0.32)
		color:     tint
		range:     6.5
		intensity: 3.8 * f32(level) / 255
	}
}

fn (renderer &DoomRenderer) pool_light(index int) ?v3d.Light {
	mesh := &renderer.geometry.meshes[index]
	span := mesh.high - mesh.low
	level := renderer.heights[index].light
	if mesh.subsectors.len == 0 || span.y < 1.4 || span.x * span.z < 4 || level < 128 {
		return none
	}
	center := (mesh.low + mesh.high).scale(0.5)
	return v3d.Light{
		kind:      .point
		position:  center + v3d.vec3(span.x * 0.22, span.y * 0.24, span.z * 0.12)
		color:     v3d.color(0.39, 0.62, 1)
		range:     6.5
		intensity: 5.6 * f32(level) / 255
	}
}

fn light_in_view(light &v3d.Light, frustum &v3d.Frustum) bool {
	if light.intensity <= 0 {
		return false
	}
	radius := v3d.vec3(light.range, light.range, light.range)
	return frustum.intersects(v3d.aabb(light.position - radius, light.position + radius))
}

fn (renderer &DoomRenderer) ceiling_light(index int, name string) ?v3d.Light {
	heights := renderer.heights[index]
	mesh := &renderer.geometry.meshes[index]
	if mesh.subsectors.len == 0 || heights.light <= 0 || heights.ceil - heights.floor < 12 {
		return none
	}
	// Recessed fixtures shine from just below the nearest surrounding ceiling.
	mut rim := heights.ceil
	for neighbor in renderer.geometry.neighbors[index] {
		ceiling := renderer.heights[neighbor].ceil
		if ceiling > heights.floor + 12 {
			rim = math.min(rim, ceiling)
		}
	}
	center := (mesh.low + mesh.high).scale(0.5)
	tint := match name {
		'TLITE6_4' { v3d.color(1, 0.52, 0.24) }
		'TLITE6_5' { v3d.color(0.65, 0.82, 1) }
		else { v3d.color(1, 0.93, 0.72) }
	}
	return v3d.Light{
		kind:      .point
		position:  v3d.vec3(center.x, (rim - 7) * unit_scale, center.z)
		color:     tint
		range:     9
		intensity: 5.2 * f32(heights.light) / 255
	}
}

fn thing_light(thing &DoomThing) ?v3d.Light {
	if thing.name.len < 4 || thing.sprite.height <= 0 {
		return none
	}
	tint, radius, power := match thing.name[..4] {
		'CAND', 'CBRA' { v3d.color(1, 0.72, 0.35), f32(5), f32(2.2) }
		'COLU' { v3d.color(0.48, 0.82, 1), f32(7), f32(2.4) }
		'TRED', 'SMRT' { v3d.color(1, 0.29, 0.14), f32(8), f32(2.8) }
		'TBLU', 'SMBT' { v3d.color(0.25, 0.48, 1), f32(8), f32(2.8) }
		'TGRN', 'SMGT' { v3d.color(0.28, 1, 0.35), f32(8), f32(2.8) }
		'BAL1', 'BAL2', 'MISL', 'BEXP' { v3d.color(1, 0.42, 0.15), f32(6), f32(2.6) }
		'BAL7', 'BOSF' { v3d.color(0.38, 1, 0.23), f32(6), f32(2.6) }
		'PLSS', 'PLSE' { v3d.color(0.28, 0.57, 1), f32(6), f32(2.6) }
		else { return none }
	}
	return v3d.Light{
		kind:      .point
		position:  world(thing.x, thing.y, thing.z + thing.sprite.top - thing.sprite.height * f32(0.2))
		color:     tint
		range:     radius
		intensity: power * 1.5
	}
}
