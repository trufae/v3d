module main

import math
import term.ui as tui
import time
import v3d
import vit

fn test_enemy_needs_three_hits_to_award_score_and_supplies() {
	terrain := Terrain{ seed: 123 }
	mut player := Plane{ position: v3d.vec3(96, 290, 95) }
	target := Plane{ position: v3d.vec3(96, 290, 60) }
	mut combat := Combat{ enemies: [Enemy{ plane: target, previous: target.location() }] }
	previous := player.location()
	for armor in [2, 1, 0] {
		combat.tracers << new_tracer(&player, player.forward(), .player)
		combat.advance_tracers(mut player, previous, &terrain, 0.15)
		if armor > 0 {
			assert combat.enemies[0].armor == armor
			assert combat.score == 0 && combat.pickups.len == 0
		}
	}
	assert combat.enemies.len == 0
	assert combat.score == 100
	assert combat.pickups.len >= 1 && combat.pickups.len <= 3
	assert combat.bursts.len == 1
}

fn test_enemy_fires_at_the_player_and_depletes_shield() {
	terrain := Terrain{ seed: 123 }
	mut player := Plane{ position: v3d.vec3(96, 290, 96) }
	shooter := Plane{ position: v3d.vec3(96, 290, 28), heading: f32(math.pi) }
	mut combat := Combat{ enemies: [Enemy{ plane: shooter, previous: shooter.location(), fire_wait: 0 }] }
	previous := player.location()
	combat.move_enemies(&player, &terrain, 0)
	assert combat.tracers.len == 1 && combat.tracers[0].faction == .enemy
	combat.advance_tracers(mut player, previous, &terrain, 0.4)
	assert combat.shield == 9 && !player.crashed()
	assert combat.bursts[0].hit
	assert math.abs(player.heading) >= 0.12
	for shield := 8; shield >= 0; shield-- {
		combat.tracers << new_tracer(&shooter, shooter.forward(), .enemy)
		combat.advance_tracers(mut player, previous, &terrain, 0.4)
		assert combat.shield == shield
		assert player.crashed() == (shield == 0)
	}
	assert combat.shield == 0 && player.status == .shot_down
}

fn test_enemy_spawns_wait_until_the_sky_is_clear() {
	terrain := Terrain{ seed: 123 }
	mut player := Plane{ position: v3d.vec3(96, 290, 96) }
	previous := player.location()
	mut combat := Combat{}
	first_delay := combat.spawn_wait
	combat.advance(mut player, previous, &terrain, first_delay - 0.25, false)
	assert combat.enemies.len == 0
	combat.advance(mut player, previous, &terrain, 0.25, false)
	assert combat.enemies.len == 1
	next_delay := combat.spawn_wait
	combat.advance(mut player, previous, &terrain, 1, false)
	assert combat.enemies.len == 1
	combat.enemies.clear()
	combat.advance(mut player, previous, &terrain, next_delay - 0.25, false)
	assert combat.enemies.len == 0
	combat.advance(mut player, previous, &terrain, 0.25, false)
	assert combat.enemies.len == 1
}

fn test_boost_uses_more_gas_and_flying_through_drops_restores_supplies() {
	mut normal := Combat{}
	mut boosting := Combat{}
	normal.burn_gas(5, false)
	boosting.burn_gas(5, true)
	assert boosting.gas < normal.gas && normal.gas < full_gas
	boosting.burn_gas(100, true)
	assert boosting.gas == 0

	point := WorldPoint{ChunkCoord{}, v3d.vec3(80, 80, 96)}
	mut combat := Combat{
		gas:    7
		shield: 7
		ammo:   10
	}
	for kind in [Supply.shield, .gas, .ammo] {
		combat.pickups << Pickup{ location: point, kind: kind, age: 0.8 }
	}
	player := Plane{ position: v3d.vec3(98, 80, 106) }
	previous := WorldPoint{ChunkCoord{}, v3d.vec3(60, 80, 106)}
	combat.collect(&player, previous, 0.04)
	assert combat.pickups.len == 0
	assert combat.gas == full_gas && combat.shield == full_shield && combat.ammo == 46
}

fn test_each_crash_costs_one_life_and_game_over_resets_score() {
	mut flight := new_flight(123)!
	flight.combat.score = 200
	for remaining in [2, 1, 0] {
		flight.plane.position = v3d.vec3(96, -1, 96)
		flight.step(Controls{}, 0.02, false)
		flight.step(Controls{}, 0.02, false)
		assert flight.plane.crashed()
		assert flight.combat.lives == remaining && flight.combat.score == 200
		previous_seed := flight.terrain.seed
		flight.key_down(.r, u64(3 - remaining) * u64(time.second))!
		assert !flight.plane.crashed()
		assert flight.combat.shield == full_shield && flight.combat.gas == full_gas
		if remaining > 0 {
			assert flight.combat.lives == remaining && flight.combat.score == 200
			assert flight.terrain.seed == previous_seed
		} else {
			assert flight.combat.lives == 3 && flight.combat.score == 0
			assert flight.terrain.seed != previous_seed
		}
	}
}

fn test_minimap_is_north_up_across_chunk_boundaries() {
	mut flight := new_flight(123)!
	flight.plane = Plane{ position: v3d.vec3(175, 80, 20) }
	flight.combat.enemies = [Enemy{
		plane: Plane{ chunk: ChunkCoord{1, -1}, position: v3d.vec3(10, 80, 145) }
	}]
	flight.combat.pickups = [
		Pickup{ location: WorldPoint{ChunkCoord{}, v3d.vec3(156, 80, 20)}, kind: .shield, age: 1 },
		Pickup{ location: WorldPoint{ChunkCoord{}, v3d.vec3(175, 80, 113)}, kind: .gas, age: 1 },
		Pickup{ location: WorldPoint{ChunkCoord{1, 0}, v3d.vec3(80, 80, 20)}, kind: .ammo, age: 1 },
	]
	cells := flight.minimap()
	assert cells[minimap_width / 2] == `N`
	assert cells[(minimap_height / 2) * minimap_width + minimap_width / 2] == `^`
	assert cells[3 * minimap_width + 9] == `.`
	assert cells[4 * minimap_width + 7] == `S`
	assert cells[6 * minimap_width + 8] == `G`
	assert cells[4 * minimap_width + 12] == `B`
}

fn test_minimap_shows_terrain_across_chunk_boundaries() {
	mut flight := new_flight(1)!
	flight.plane = Plane{ chunk: ChunkCoord{0, -1}, position: v3d.vec3(144, 200, 0) }
	flight.terrain.stream(flight.plane.chunk)
	mono := flight.minimap_cells(.ascii)
	color := flight.minimap_cells(.braille)
	if mosaic := vit.Mode.from('mosaic') {
		assert flight.minimap_cells(mosaic) == color
	}
	assert mono[2 * minimap_width + 10].glyph == `~`
	assert mono[5 * minimap_width + 12].glyph == `,`
	assert mono[7 * minimap_width + 11].glyph == `%`
	assert mono[7 * minimap_width + 15].glyph == `*`
	assert color[2 * minimap_width + 10].bg or { u32(0) } > 0
	assert color[2 * minimap_width + 10].bg != color[7 * minimap_width + 15].bg
	assert color[minimap_mid_y * minimap_width + minimap_mid_x].glyph == `^`
}

fn test_midair_collision_costs_two_shield_points_and_keeps_drops_after_respawn() {
	for shield in [full_shield, 2, 1] {
		mut flight := new_flight(123)!
		flight.plane = Plane{ position: v3d.vec3(96, 280, 95) }
		flight.combat.shield = shield
		enemy := Plane{ position: v3d.vec3(96, 280, 75), heading: f32(math.pi), speed: enemy_speed }
		flight.combat.enemies = [Enemy{ plane: enemy, previous: enemy.location() }]
		flight.step(Controls{}, 0.15, false)
		assert flight.combat.shield == math.max(0, shield - 2)
		assert flight.combat.enemies.len == 0 && flight.combat.score == 100
		drops := flight.combat.pickups.len
		assert drops >= 1 && drops <= 3
		if shield <= 2 {
			assert flight.plane.status == .midair_crash && flight.combat.lives == 2
			flight.restart(456)!
			assert flight.combat.pickups.len == drops && flight.combat.score == 100
		} else {
			assert flight.plane.status == .flying && flight.combat.lives == 3
		}
	}
}

fn test_midair_near_miss_preserves_shield() {
	mut flight := new_flight(123)!
	flight.plane = Plane{ position: v3d.vec3(96, 280, 95) }
	enemy := Plane{ position: v3d.vec3(96, 294, 75), heading: f32(math.pi), speed: enemy_speed }
	flight.combat.enemies = [Enemy{ plane: enemy, previous: enemy.location() }]
	flight.step(Controls{}, 0.15, false)
	assert flight.plane.status == .flying && flight.combat.enemies.len == 1
	assert flight.combat.shield == full_shield
}

fn test_throttle_fire_alias_and_both_wheel_axes() {
	mut flight := new_flight(123)!
	flight.plane = Plane{ position: v3d.vec3(96, 200, 96) }
	now := time.sys_mono_now()
	flight.key_down(.plus, now)!
	flight.key_down(.plus, now)!
	flight.key_down(.minus, now)!
	flight.step(Controls{}, 0.02, false)
	assert flight.plane.speed == 80
	flight.step(Controls{ boost: true }, 0.02, false)
	assert flight.plane.speed == boost_speed
	flight.step(Controls{}, 0.02, false)
	assert flight.plane.speed == 80
	flight.key_down(.p, now)!
	flight.key_down(.f, now)!
	flight.advance(now)
	assert flight.combat.ammo == starting_ammo - 1 && flight.combat.tracers.len == 1

	pitch := flight.plane.pitch
	flight.scroll(&tui.Event{ typ: .mouse_scroll, utf8: '\x1b[<64;10;10M' })
	assert math.abs(flight.plane.pitch - pitch - wheel_turn_step) < 0.0001
	flight.scroll(&tui.Event{ typ: .mouse_scroll, utf8: '\x1b[<65;10;10M' })
	assert math.abs(flight.plane.pitch - pitch) < 0.0001
	flight.scroll(&tui.Event{ typ: .mouse_scroll, utf8: '\x1b[<67;10;10M' })
	assert flight.plane.heading == -wheel_turn_step
	flight.scroll(&tui.Event{ typ: .mouse_scroll, utf8: '\x1b[<66;10;10M' })
	assert flight.plane.heading == 0
	assert wheel_direction(&tui.Event{ direction: .left }) == .right
	assert wheel_direction(&tui.Event{ direction: .right }) == .left
	assert wheel_direction(&tui.Event{ direction: .up, modifiers: .shift }) == .left
	assert wheel_direction(&tui.Event{ direction: .down, modifiers: .shift }) == .right
}

fn test_keyboard_pitch_directions() {
	mut flight := new_flight(123)!
	now := u64(time.second)
	for key, direction in {
		tui.KeyCode.w:    -1
		tui.KeyCode.j:    -1
		tui.KeyCode.up:   -1
		tui.KeyCode.s:    1
		tui.KeyCode.k:    1
		tui.KeyCode.down: 1
	} {
		flight.keys.clear()
		flight.plane = Plane{ position: v3d.vec3(96, 280, 96) }
		flight.last_tick = now
		flight.key_down(key, now)!
		flight.advance(now + u64(25 * time.millisecond))
		assert flight.plane.pitch * f32(direction) > 0
	}
}

fn test_pitch_matches_yaw_through_turn_acceleration() {
	terrain := Terrain{ seed: 123 }
	for input in [f32(1), -1] {
		position := v3d.vec3(96, 150, 96)
		mut pitching := Plane{ position: position }
		mut turning := Plane{ position: position }
		for _ in 0 .. 80 {
			pitching.move(Controls{ pitch: input }, 0.025, &terrain)
			turning.move(Controls{ yaw: input }, 0.025, &terrain)
			assert math.abs(pitching.pitch - turning.heading) < 0.0001
		}
	}
}

fn test_new_game_rebuilds_world_and_encounters_from_the_new_seed() {
	mut flight := new_flight(123)!
	old_texture := flight.terrain_material.texture.sample(0.15, 0.27)
	flight.terrain.stream(ChunkCoord{})
	player := Plane{ position: v3d.vec3(96, 160, 96) }
	flight.combat.spawn_enemy(&player, &flight.terrain)
	old_enemy := flight.combat.enemies[0].plane.location()
	flight.combat.lives = 0
	flight.restart(456)!
	assert flight.terrain.seed == 456
	assert flight.terrain.chunks.all(!it.loaded)
	assert flight.terrain_material.texture.sample(0.15, 0.27) != old_texture
	assert flight.combat.enemies.len == 0
	flight.combat.spawn_enemy(&player, &flight.terrain)
	assert flight.combat.enemies[0].plane.location() != old_enemy
}

fn test_pitch_loops_in_both_directions_and_camera_stays_continuous() {
	terrain := Terrain{ seed: 123 }
	for input in [f32(1), -1] {
		mut plane := Plane{ position: v3d.vec3(96, if input > 0 { f32(130) } else { f32(200) }, 96) }
		mut rotated := f32(0)
		for _ in 0 .. 320 {
			before := plane.pitch
			plane.move(Controls{ pitch: input }, 0.025, &terrain)
			change := plane.pitch - before
			rotated += f32(math.atan2(math.sinf(change), math.cosf(change)))
		}
		assert rotated * input > 2 * math.pi
		assert plane.status == .flying
	}
	mut plane := Plane{ position: v3d.vec3(96, 280, 96), pitch: f32(math.pi / 2 - 0.01) }
	before := plane.chase_camera(&terrain)
	plane.pitch += 0.02
	after := plane.chase_camera(&terrain)
	assert before.up().dot(after.up()) > 0.99
	plane.pitch = f32(math.pi)
	assert plane.chase_camera(&terrain).up().y < -0.9
}
