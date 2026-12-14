module main

import v3d
import math

const max_scene_lights = 8

fn (renderer &DoomRenderer) scene_lights(frustum &v3d.Frustum) []v3d.Light {
	if !renderer.settings.lights {
		return []
	}
	eye := renderer.camera.position
	mut lights := []v3d.Light{cap: max_scene_lights}
	// Offset the fill from the eye so nearby props cast visible shadows.
	lights << v3d.Light{
		kind:      .point
		position:  eye + renderer.camera.right().scale(0.32) + renderer.camera.up().scale(0.16)
		color:     v3d.color(1, 0.87, 0.72)
		range:     10
		intensity: 0.85
	}
	if renderer.player_sprites[1].name != '' {
		lights << v3d.Light{
			kind:      .point
			position:  eye + renderer.camera.forward().scale(0.18)
			color:     v3d.color(1, 0.66, 0.3)
			range:     11
			intensity: 1.8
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
		if sector.ceilpic.starts_with('TLITE') {
			light := renderer.ceiling_light(i, sector.ceilpic) or { continue }
			if light_in_view(&light, frustum) {
				fixtures << light
			}
		}
	}
	fixtures.sort_with_compare(fn [eye] (a &v3d.Light, b &v3d.Light) int {
		delta_a := a.position - eye
		delta_b := b.position - eye
		difference := (delta_a.dot(delta_a) - delta_b.dot(delta_b))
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
		lights << light
	}
	return lights
}

fn light_in_view(light &v3d.Light, frustum &v3d.Frustum) bool {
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
		intensity: 3 * f32(heights.light) / 255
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
		intensity: power
	}
}
