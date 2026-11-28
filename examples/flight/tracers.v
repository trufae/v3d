module main

import math
import v3d

const fire_interval = f32(0.11)
const aircraft_radius = f32(5)

enum Faction {
	player
	enemy
}

struct Tracer {
	muzzle    WorldPoint
	direction v3d.Vec3
	faction   Faction
mut:
	distance f32
}

fn new_tracer(plane &Plane, direction v3d.Vec3, faction Faction) Tracer {
	scale := if faction == .enemy { enemy_scale } else { f32(1) }
	muzzle := plane.location().moved(plane.forward().scale(-nose.z * scale))
	return Tracer{ muzzle: muzzle, direction: direction, faction: faction }
}

fn (tracer Tracer) speed() f32 {
	return if tracer.faction == .player { f32(290) } else { f32(185) }
}

fn (mut combat Combat) advance_tracers(mut player Plane, previous WorldPoint, terrain &Terrain, dt f32) {
	mut live := 0
	for mut tracer in combat.tracers {
		muzzle := tracer.muzzle.relative_to(player.chunk)
		from := muzzle + tracer.direction.scale(tracer.distance)
		tracer.distance += dt * tracer.speed()
		end := muzzle + tracer.direction.scale(tracer.distance)
		obstacle := terrain_fraction(terrain, player.chunk, from, end)
		if tracer.faction == .player {
			if combat.hit_enemy(from, end, player.chunk, obstacle, terrain) {
				continue
			}
		} else if !player.crashed() {
			if hit := sphere_crossing(from - previous.relative_to(player.chunk), end - player.position, v3d.Vec3{}, aircraft_radius) {
				if hit <= obstacle {
					combat.player_hit(mut player, from + (end - from).scale(hit), terrain.seed)
					continue
				}
			}
		}
		if obstacle == 1 && tracer.distance < tracer.speed() * 1.1 {
			combat.tracers[live] = tracer
			live++
		}
	}
	combat.tracers.trim(live)
	combat.enemies = combat.enemies.filter(it.armor > 0)
}

fn (mut combat Combat) hit_enemy(from v3d.Vec3, end v3d.Vec3, origin ChunkCoord, obstacle f32, terrain &Terrain) bool {
	mut first := -1
	mut nearest := obstacle
	for i, enemy in combat.enemies {
		if enemy.armor == 0 {
			continue
		}
		old := enemy.previous.relative_to(origin)
		current := enemy.plane.location().relative_to(origin)
		if hit := sphere_crossing(from - old, end - current, v3d.Vec3{}, aircraft_radius * enemy_scale) {
			if hit <= nearest {
				first = i
				nearest = hit
			}
		}
	}
	if first < 0 {
		return false
	}
	combat.enemies[first].armor--
	if combat.enemies[first].armor == 0 {
		combat.enemy_destroyed(combat.enemies[first].plane.location(), terrain)
	}
	return true
}

// Sweeping the whole movement segment catches hits and pickups between frames.
fn sphere_crossing(start v3d.Vec3, end v3d.Vec3, center v3d.Vec3, radius f32) ?f32 {
	offset := start - center
	c := offset.dot(offset) - radius * radius
	if c <= 0 {
		return f32(0)
	}
	step := end - start
	a := step.dot(step)
	b := offset.dot(step)
	discriminant := b * b - a * c
	if a <= 0 || b >= 0 || discriminant < 0 {
		return none
	}
	entry := (-b - math.sqrtf(discriminant)) / a
	if entry > 1 {
		return none
	}
	return entry
}

fn terrain_fraction(terrain &Terrain, origin ChunkCoord, start v3d.Vec3, end v3d.Vec3) f32 {
	delta := end - start
	steps := math.max(1, int(math.ceil(delta.length() / 4)))
	for i in 0 .. steps + 1 {
		t := f32(i) / f32(steps)
		point := start + delta.scale(t)
		if point.y <= terrain.surface_at(origin, point) {
			// Reserve 1 for a completely clear segment, including its endpoint.
			return math.min(t, f32(0.9999))
		}
	}
	return 1
}

fn (mut flight Flight) draw_tracers() {
	black := v3d.Stroke{ color: v3d.color(0.002, 0.002, 0.002) }
	yellow := v3d.Stroke{ color: v3d.color(1.3, 0.96, 0.025) }
	red := v3d.Stroke{ color: v3d.color(1.45, 0.025, 0.08) }
	orange := v3d.Stroke{ color: v3d.color(1.6, 0.32, 0.055) }
	for tracer in flight.combat.tracers {
		muzzle := tracer.muzzle.relative_to(flight.plane.chunk)
		start_distance := math.max(0, tracer.distance - 32)
		segment_start := muzzle + tracer.direction.scale(start_distance)
		color_split := muzzle + tracer.direction.scale(mix(start_distance, tracer.distance, 0.3))
		segment_end := muzzle + tracer.direction.scale(tracer.distance)
		back, front := if tracer.faction == .player { black, yellow } else { red, orange }
		flight.frame.draw_line(segment_start, color_split, 1, back)
		flight.frame.draw_line(color_split, segment_end, 1, front)
	}
}
