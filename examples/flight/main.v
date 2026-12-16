module main

import examples.stivsettings
import examples.termkeys
import math
import term.ui as tui
import time
import v3d

const sky_color = v3d.Color{0.56, 0.85, 1.18}
const fog_density = f32(0.003)
const wheel_turn_step = f32(0.085)
const flight_keys = [tui.KeyCode.w, .a, .s, .d, .h, .j, .k, .l, .up, .down, .left, .right, .space,
	.f, .p]

fn settings_direction(code tui.KeyCode) tui.KeyCode {
	return match code {
		.w, .k { .up }
		.s, .j { .down }
		.a, .h { .left }
		.d, .l { .right }
		else { code }
	}
}

fn (mut flight Flight) settings_key(code tui.KeyCode, selection int, keys []tui.KeyCode) ?int {
	match code {
		.up { return (selection + keys.len - 1) % keys.len }
		.down { return (selection + 1) % keys.len }
		.f, .p, .space, .left, .right {
			setting := keys[selection]
			flight.settings.adjust(if setting == ._5 && code == .left { ._6 } else { setting })
			return selection
		}
		else { return none }
	}
}

struct Flight {
	water_mesh  v3d.Mesh
	model       []v3d.Object
	enemy_model []v3d.Object
	pickup_mesh v3d.Mesh
mut:
	terrain_material v3d.Material
	sun              v3d.Vec3
	last_tick        u64
	keys             termkeys.Keys
	settings         stivsettings.Settings
	menu_open        bool
	plane            Plane
	terrain          Terrain
	scene            v3d.Scene
	frame            v3d.Frame
	pixels           []u8
	combat           Combat
}

fn new_flight(seed u64) !&Flight {
	model := plane_model()
	mut flight := &Flight{
		water_mesh:  sea_mesh()
		model:       model
		enemy_model: enemy_model(model)
		pickup_mesh: v3d.box(v3d.vec3(pickup_size, pickup_size, pickup_size))
		scene:       v3d.Scene{
			objects:    []v3d.Object{cap: cache_width * cache_width + 4}
			background: sky_color
			ambient:    v3d.color(0.46, 0.47, 0.52)
			lights:     [v3d.Light{ direction: v3d.vec3(-0.6, 0.88, 0.4), intensity: 0.85 }]
			fog:        v3d.Fog{ color: sky_color, density: fog_density }
			mirror:     v3d.MirrorPlane{}
		}
	}
	flight.reset_game(seed)!
	return flight
}

fn (mut flight Flight) reset_game(seed u64) ! {
	terrain := Terrain{ seed: seed }
	texture := terrain_texture(seed)!
	plane := spawn_plane(&terrain, ChunkCoord{}, seed)
	flight.terrain = terrain
	flight.plane = plane
	flight.sun = sun_direction(plane, &terrain)
	flight.terrain_material = v3d.Material{
		texture: texture
		filter:  .linear
		shader:  shade_terrain
		bump:    v3d.BumpMap{ texture: texture, strength: 0.015 }
	}
	flight.combat = Combat{}
}

fn (mut flight Flight) restart(seed u64) ! {
	if flight.combat.lives == 0 {
		flight.reset_game(seed)!
	} else {
		flight.plane = spawn_plane(&flight.terrain, flight.plane.chunk, seed)
		flight.combat.next_life()
	}
	flight.keys.stop_movement(flight_keys)
	flight.last_tick = 0
}

fn (mut flight Flight) key_down(code tui.KeyCode, now u64) !bool {
	if code in [.comma, .escape, .q] {
		if !flight.keys.down(code, now) {
			return false
		}
		if code == .q || (code == .escape && !flight.menu_open) {
			return true
		}
		flight.toggle_settings(now)
		return false
	}
	if flight.menu_open {
		if code in [._0, ._1, ._2, ._3, ._4, ._5, ._6, ._7, ._8, ._9] && flight.keys.down(code, now) {
			flight.settings.adjust(code)
		}
		return false
	}
	if code in [.plus, .equal, .minus] && flight.plane.status == .flying {
		change := if code == .minus { f32(-10) } else { f32(10) }
		flight.plane.throttle = f32(math.clamp(flight.plane.throttle + change, min_cruise_speed,
			max_cruise_speed))
		return false
	}
	if code == .r && flight.plane.crashed() && flight.keys.down(code, now) {
		flight.restart(fresh_seed()!)!
		flight.last_tick = now
	}
	if code in flight_keys && flight.keys.down(code, now) {
		flight.keys.tap(code)
	}
	return false
}

fn (mut flight Flight) toggle_settings(now u64) {
	flight.menu_open = !flight.menu_open
	flight.keys.stop_movement(flight_keys)
	flight.last_tick = now
}

fn (mut flight Flight) turn_with_wheel(direction tui.Direction) {
	if flight.menu_open || flight.plane.status != .flying {
		return
	}
	match direction {
		.up, .down {
			turn := if direction == .up { wheel_turn_step } else { -wheel_turn_step }
			flight.plane.pitch = wrap_angle(flight.plane.pitch + turn)
		}
		.left, .right {
			turn := if direction == .right { wheel_turn_step } else { -wheel_turn_step }
			flight.plane.heading += turn
			flight.plane.bank = f32(math.clamp(flight.plane.bank + turn * 2, -0.95, 0.95))
		}
		else {}
	}
}

fn (mut flight Flight) advance(now u64) {
	dt := if flight.last_tick == 0 || now <= flight.last_tick {
		f32(0)
	} else {
		f32(math.min(f64(now - flight.last_tick) / f64(time.second), 0.15))
	}
	flight.last_tick = now
	keys := &flight.keys
	has_gas := flight.combat.gas > 0
	controls := Controls{
		pitch: f32(int(keys.active(.s, now) || keys.active(.k, now) || keys.active(.down, now)) -
			int(keys.active(.w, now) || keys.active(.j, now) || keys.active(.up, now)))
		yaw:   f32(int(keys.active(.d, now) || keys.active(.right, now)) -
			int(keys.active(.a, now) || keys.active(.left, now)))
		roll:  f32(int(keys.active(.l, now)) - int(keys.active(.h, now)))
		boost: has_gas && keys.held(.space, now)
		glide: !has_gas
	}
	firing := keys.active(.f, now) || keys.active(.p, now)
	flight.keys.clear_taps()
	flight.step(controls, dt, firing)
}

fn (mut flight Flight) step(controls Controls, dt f32, firing bool) {
	previous := flight.plane.location()
	was_flying := !flight.plane.crashed()
	flight.plane.advance(controls, dt, &flight.terrain)
	flight.combat.advance(mut flight.plane, previous, &flight.terrain, dt, firing)
	if was_flying && flight.plane.crashed() {
		flight.combat.lives = math.max(0, flight.combat.lives - 1)
		flight.combat.shield = 0
	}
}

fn (flight &Flight) hud_text(counts_only bool) string {
	combat := &flight.combat
	gas := int(math.ceil(combat.gas))
	if counts_only {
		return 'S ${combat.shield}/10 G ${gas}/10 B ${combat.ammo} Score ${combat.score} Lives ${combat.lives}'
	}
	return 'Shield ${combat.shield}/10  Gas ${gas}/10  Bullets ${combat.ammo}  Score ${combat.score}  Lives ${combat.lives}'
}

fn (flight &Flight) game_over_text() string {
	return 'GAME OVER  Final score ${flight.combat.score}  R new game'
}

fn (flight &Flight) status_message() string {
	mut status := match flight.plane.status {
		.sea_crash { 'CRASHED INTO THE SEA' }
		.terrain_crash { 'CRASHED INTO TERRAIN' }
		.shot_down { 'SHOT DOWN' }
		.midair_crash { 'MIDAIR COLLISION' }
		.stalled { 'STALL  Recovering at ${int(service_ceiling - stall_drop)} m' }
		.flying {
			if flight.plane.speed == boost_speed {
				'BOOST'
			} else if flight.combat.gas == 0 {
				'OUT OF GAS  GLIDING'
			} else {
				''
			}
		}
	}
	if flight.plane.status == .flying && flight.plane.position.y < 22
		&& flight.terrain.ground_at(flight.plane.chunk, flight.plane.position) <= 0 {
		status += if status.len > 0 { '  LOW WATER' } else { 'LOW WATER' }
	}
	return status
}

fn (flight &Flight) telemetry_text() string {
	return 'Altitude ${math.max(0, int(flight.plane.position.y))} m  Speed ${int(flight.plane.speed)} m/s'
}

fn (flight &Flight) status_text() string {
	restart := if flight.plane.crashed() { '  R restart' } else { '' }
	return flight.telemetry_text() + '  ' + flight.status_message() + restart
}

fn (mut flight Flight) render(width int, height int) ! {
	flight.terrain.stream(flight.plane.chunk)
	flight.scene.objects.clear()
	for chunk in flight.terrain.chunks {
		flight.scene.objects << v3d.Object{
			mesh:      chunk.mesh
			material:  flight.terrain_material
			transform: v3d.Transform{ position: chunk.coord.offset(flight.plane.chunk) }
		}
	}
	if !flight.plane.crashed() {
		flight.plane.add_model(flight.model, flight.plane.chunk, mut flight.scene)
	}
	for enemy in flight.combat.enemies {
		enemy.plane.add_model(flight.enemy_model, flight.plane.chunk, mut flight.scene)
	}
	flight.add_pickups(mut flight.scene)
	flight.scene.objects << v3d.Object{
		id:       2
		mesh:     flight.water_mesh
		material: v3d.Material{
			texture:    flight.terrain_material.texture
			filter:     .linear
			shader:     shade_sea
			unlit:      true
			reflection: v3d.Reflection{ mode: .planar, strength: 0.55 }
		}
	}
	camera := flight.plane.chase_camera(&flight.terrain)
	flight.frame.resize(width, height)!
	options := flight.settings.options
	flight.frame.begin(camera, flight.scene.background)!
	flight.frame.draw_scene(&flight.scene, options)!
	if flight.combat.tracers.len > 0 {
		flight.draw_tracers()
	}
	flight.frame.finish(options.post_process)
	if flight.pixels.len != width * height * 3 {
		flight.pixels = []u8{len: width * height * 3}
	}
	copy(mut flight.pixels, flight.frame.rgb())
	flight.paint_sun(camera)
	density := if options.fog { fog_density } else { f32(0) }
	paint_clouds(&flight.frame, camera, &flight.terrain, flight.plane.chunk, density, mut flight.pixels)
	flight.paint_airbursts(camera)
	if flight.plane.crashed() {
		flight.paint_crash(camera)
	}
}

fn (mut flight Flight) render_at(width int, height int, now u64) ! {
	flight.render(width, height)!
	if !flight.menu_open && flight.plane.speed == boost_speed {
		flight.paint_speed_lines(now)
	}
}
