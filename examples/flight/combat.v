module main

import math
import v3d

const full_shield = 10
const full_gas = f32(10)
const starting_ammo = 90
const enemy_speed = f32(38)
const enemy_scale = f32(1.65)
const pickup_size = f32(9)
const pickup_collect_radius = f32(12)

struct WorldPoint {
	chunk    ChunkCoord
	position v3d.Vec3
}

fn (point WorldPoint) relative_to(origin ChunkCoord) v3d.Vec3 {
	return point.position + point.chunk.offset(origin)
}

fn (point WorldPoint) moved(delta v3d.Vec3) WorldPoint {
	chunk, position := rebase(point.chunk, point.position + delta)
	return WorldPoint{chunk, position}
}

fn (plane &Plane) location() WorldPoint {
	return WorldPoint{plane.chunk, plane.position}
}

fn (terrain &Terrain) surface_at(origin ChunkCoord, position v3d.Vec3) f32 {
	chunk, local := rebase(origin, position)
	return math.max(0, terrain.ground_at(chunk, local))
}

struct Enemy {
mut:
	plane     Plane
	previous  WorldPoint
	armor     int = 3
	fire_wait f32 = 0.8
}

enum Supply {
	shield
	gas
	ammo
}

struct Pickup {
	location WorldPoint
	kind     Supply
mut:
	age f32
}

fn (pickup Pickup) center(origin ChunkCoord) v3d.Vec3 {
	return pickup.location.relative_to(origin) + v3d.vec3(0, math.sinf(pickup.age * 3) * 1.4, 0)
}

struct Airburst {
	location WorldPoint
	hit      bool
mut:
	age f32
}

struct Combat {
mut:
	shield     int = full_shield
	gas        f32 = full_gas
	ammo       int = starting_ammo
	score      int
	lives      int = 3
	enemies    []Enemy
	tracers    []Tracer
	pickups    []Pickup
	bursts     []Airburst
	encounters int
	spawn_wait f32 = 1
	fire_wait  f32
	hits       int
}

fn (mut combat Combat) next_life() {
	combat = Combat{
		lives:      combat.lives
		score:      combat.score
		pickups:    combat.pickups
		encounters: combat.encounters
	}
}

fn (mut combat Combat) burn_gas(dt f32, boosting bool) {
	rate := if boosting { f32(0.38) } else { f32(0.075) }
	combat.gas = math.max(0, combat.gas - rate * dt)
}

fn (mut combat Combat) advance(mut player Plane, previous WorldPoint, terrain &Terrain, dt f32, firing bool) {
	for mut burst in combat.bursts {
		burst.age += dt
	}
	combat.bursts = combat.bursts.filter(it.age < if it.hit { f32(0.36) } else { f32(3) })
	if player.crashed() {
		combat.tracers.clear()
		return
	}
	combat.burn_gas(dt, player.speed == boost_speed)
	if combat.enemies.len == 0 {
		combat.spawn_wait = math.max(0, combat.spawn_wait - dt)
		if combat.spawn_wait == 0 {
			combat.spawn_enemy(&player, terrain)
			combat.spawn_wait = 8
		}
	}
	combat.move_enemies(&player, terrain, dt)
	combat.fire_wait = math.max(0, combat.fire_wait - dt)
	if firing && combat.fire_wait == 0 && combat.ammo > 0 && player.status == .flying {
		combat.tracers << new_tracer(&player, player.forward(), .player)
		combat.ammo--
		combat.fire_wait = fire_interval
	}
	combat.advance_tracers(mut player, previous, terrain, dt)
	if !player.crashed() {
		combat.check_ramming(mut player, previous, terrain)
	}
	if !player.crashed() {
		combat.collect(&player, previous, dt)
	}
}

fn (mut combat Combat) player_hit(mut player Plane, position v3d.Vec3, seed u64) {
	combat.shield = math.max(0, combat.shield - 1)
	if combat.shield == 0 {
		player.crash(Impact{.shot_down, player.position})
		return
	}
	combat.bursts << Airburst{ location: WorldPoint{player.chunk, position}, hit: true }
	combat.hits++
	// A hit kicks the flight path and banks the plane. Normal steering can recover it.
	side := if random_at(seed, combat.hits, 91) < 0.5 { f32(-1) } else { f32(1) }
	tilt := if random_at(seed, combat.hits, 92) < 0.5 { f32(-1) } else { f32(1) }
	player.heading += side * (0.12 + 0.12 * random_at(seed, combat.hits, 93))
	angle := player.pitch + tilt * (0.08 + 0.10 * random_at(seed, combat.hits, 94))
	player.pitch = wrap_angle(angle)
	player.bank = f32(math.clamp(player.bank + side * 0.42, -1.1, 1.1))
}

fn (mut combat Combat) check_ramming(mut player Plane, previous WorldPoint, terrain &Terrain) {
	from := previous.relative_to(player.chunk)
	player_extent := player.collision_extent()
	mut first := -1
	mut nearest := f32(1)
	for i, enemy in combat.enemies {
		old := enemy.previous.relative_to(player.chunk)
		current := enemy.plane.location().relative_to(player.chunk)
		extent := player_extent + enemy.plane.collision_extent().scale(enemy_scale)
		// Stretch the swept sphere to the combined width, height and depth of both planes.
		inverse := v3d.vec3(1 / extent.x, 1 / extent.y, 1 / extent.z)
		if hit := sphere_crossing(scaled(from - old, inverse), scaled(player.position - current,
			inverse), v3d.Vec3{}, 1) {
			if hit <= nearest {
				nearest = hit
				first = i
			}
		}
	}
	if first < 0 {
		return
	}
	enemy := combat.enemies[first]
	old := enemy.previous
	current := enemy.plane.location().relative_to(old.chunk)
	combat.enemy_destroyed(old.moved((current - old.position).scale(nearest)), terrain)
	combat.enemies.delete(first)
	combat.shield = math.max(0, combat.shield - 2)
	if combat.shield == 0 {
		player.crash(Impact{.midair_crash, from + (player.position - from).scale(nearest)})
	}
}

fn (mut combat Combat) spawn_enemy(player &Plane, terrain &Terrain) {
	serial := combat.encounters
	combat.encounters++
	right := v3d.vec3(math.cosf(player.heading), 0, math.sinf(player.heading))
	width := if serial == 0 { f32(48) } else { f32(100) }
	lateral := (random_at(terrain.seed, serial, 45) - 0.5) * width
	range := if serial == 0 { f32(85) } else { f32(108) }
	lead := player.forward().scale(range + random_at(terrain.seed, serial, 46) * 48)
	point := player.location().moved(lead + right.scale(lateral))
	ground := terrain.surface_at(point.chunk, point.position)
	height := math.max(ground + 18, point.position.y + (random_at(terrain.seed, serial, 47) - 0.5) * 24)
	position := v3d.vec3(point.position.x, height, point.position.z)
	to_player := player.location().relative_to(point.chunk) - position
	approach := (random_at(terrain.seed, serial, 48) - 0.5) * 0.7
	first_shot := if serial == 0 { f32(0.3) } else { f32(0.6) }
	combat.enemies << Enemy{
		plane:     Plane{
			chunk:    point.chunk
			position: position
			heading:  f32(math.atan2(to_player.x, -to_player.z)) + approach
			bank:     approach
			speed:    enemy_speed
		}
		previous:  WorldPoint{point.chunk, position}
		fire_wait: first_shot + random_at(terrain.seed, serial, 50) * 0.4
	}
}

fn (mut combat Combat) move_enemies(player &Plane, terrain &Terrain, dt f32) {
	mut live := 0
	for mut enemy in combat.enemies {
		target := player.location().relative_to(enemy.plane.chunk)
		if (target - enemy.plane.position).length() > view_distance {
			continue
		}
		enemy.advance(player, terrain, dt)
		if direction := enemy.firing_direction(player) {
			combat.tracers << new_tracer(&enemy.plane, direction, .enemy)
			enemy.fire_wait = 1.6
		}
		combat.enemies[live] = enemy
		live++
	}
	combat.enemies.trim(live)
}

fn (mut enemy Enemy) advance(player &Plane, terrain &Terrain, dt f32) {
	enemy.previous = enemy.plane.location()
	enemy.fire_wait = math.max(0, enemy.fire_wait - dt)
	player_position := player.location().relative_to(enemy.plane.chunk)
	delta := player_position + player.forward().scale(9) - enemy.plane.position
	angle := f32(math.atan2(delta.x, -delta.z)) - enemy.plane.heading
	turn := f32(math.atan2(math.sinf(angle), math.cosf(angle)))
	enemy.plane.heading += f32(math.clamp(turn, -0.82 * dt, 0.82 * dt))
	enemy.plane.bank = mix(enemy.plane.bank, f32(math.clamp(turn, -0.7, 0.7)), math.min(dt * 3, 1))
	forward := enemy.plane.forward()
	ahead := enemy.plane.position + forward.scale(32)
	clearance := terrain.surface_at(enemy.plane.chunk, ahead) + 12
	climb := f32(math.clamp((clearance - enemy.plane.position.y) / 36, -0.35, 0.4))
	pitch := f32(math.clamp(delta.y / math.max(delta.length(), f32(1)), -0.35, 0.4))
	enemy.plane.pitch = mix(enemy.plane.pitch, math.max(climb, pitch), math.min(dt * 2.8, 1))
	next := enemy.plane.position + enemy.plane.forward().scale(enemy_speed * dt)
	floor := terrain.surface_at(enemy.plane.chunk, next) + 5
	enemy.plane.chunk, enemy.plane.position = rebase(enemy.plane.chunk, v3d.vec3(next.x,
		math.max(next.y, floor), next.z))
}

fn (enemy &Enemy) firing_direction(player &Plane) ?v3d.Vec3 {
	if enemy.fire_wait > 0 {
		return none
	}
	target := player.location().relative_to(enemy.plane.chunk) - enemy.plane.position
	distance := target.length()
	if distance < 15 || distance > 150 {
		return none
	}
	// Lead the moving player slightly. Turning or boosting can shake a shot.
	lead := player.forward().scale(player.speed * math.min(0.22, distance / 260))
	direction := (target + lead).normalized()
	if direction.dot(enemy.plane.forward()) < 0.93 {
		return none
	}
	return direction
}

fn (mut combat Combat) enemy_destroyed(location WorldPoint, terrain &Terrain) {
	combat.score += 100
	combat.bursts << Airburst{ location: location }
	count := 1 + int(random_at(terrain.seed, combat.score, 49) * 3)
	// Put the most depleted resource in the first drop, then vary the rest.
	mut first := Supply.ammo
	if combat.gas / full_gas < f32(combat.ammo) / starting_ammo {
		first = .gas
	}
	if f32(combat.shield) / full_shield < math.min(combat.gas / full_gas, f32(combat.ammo) / starting_ammo) {
		first = .shield
	}
	for i in 0 .. count {
		angle := f32(i) * 2.4
		spread := if i == 0 { f32(0) } else { f32(12 + i * 4) }
		location_offset := v3d.vec3(math.cosf(angle) * spread, 0, math.sinf(angle) * spread)
		drop := location.moved(location_offset)
		floor := terrain.surface_at(drop.chunk, drop.position) + 10
		center := v3d.vec3(drop.position.x, math.max(drop.position.y, floor), drop.position.z)
		combat.pickups << Pickup{
			location: WorldPoint{drop.chunk, center}
			kind:     unsafe { Supply((int(first) + i) % 3) }
		}
	}
}

fn (mut combat Combat) collect(player &Plane, previous WorldPoint, dt f32) {
	previous_position := previous.relative_to(player.chunk)
	mut live := 0
	for mut pickup in combat.pickups {
		pickup.age += dt
		if pickup.age >= 28 {
			continue
		}
		if pickup.age >= 0.7 {
			if _ := sphere_crossing(previous_position, player.position, pickup.center(player.chunk),
				pickup_collect_radius) {
				match pickup.kind {
					.shield { combat.shield = math.min(full_shield, combat.shield + 4) }
					.gas { combat.gas = math.min(full_gas, combat.gas + 4) }
					.ammo { combat.ammo += 36 }
				}
				continue
			}
		}
		combat.pickups[live] = pickup
		live++
	}
	combat.pickups.trim(live)
}

fn enemy_model(player_model []v3d.Object) []v3d.Object {
	colors := [v3d.color(0.9, 0.04, 0.23), v3d.color(0.92, 0.15, 0.43), v3d.color(0.06, 0.4, 0.56)]!
	mut model := []v3d.Object{cap: player_model.len}
	for i, part in player_model {
		model << v3d.Object{
			...part
			id:        3
			material:  v3d.Material{ color: colors[i], unlit: true }
			transform: v3d.Transform{ scale: enemy_scale }
		}
	}
	return model
}

fn (flight &Flight) add_pickups(mut scene v3d.Scene) {
	for pickup in flight.combat.pickups {
		if pickup.age < 0.7 {
			continue
		}
		color := match pickup.kind {
			.shield { v3d.color(0.04, 0.9, 1.25) }
			.gas { v3d.color(0.10, 1.2, 0.18) }
			.ammo { v3d.color(1.5, 1.03, 0.06) }
		}
		scene.objects << v3d.Object{
			mesh:      flight.pickup_mesh
			material:  v3d.Material{ color: color, unlit: true }
			transform: v3d.Transform{
				position: pickup.center(flight.plane.chunk)
				rotation: v3d.vec3(0.4, pickup.age * 1.4, 0.6)
			}
		}
	}
}
