module main

import crypto.rand
import examples.stivsettings
import examples.termkeys
import math
import os
import term
import term.ui as tui
import time
import v3d
import v3d.stiv

const sky_color = v3d.Color{0.56, 0.85, 1.18}
const fog_density = f32(0.003)
const wheel_turn_step = f32(0.085)
const flight_keys = [tui.KeyCode.w, .a, .s, .d, .h, .j, .k, .l, .up, .down, .left, .right, .space,
	.f, .p]

struct Flight {
	water_mesh  v3d.Mesh
	model       []v3d.Object
	enemy_model []v3d.Object
	pickup_mesh v3d.Mesh
mut:
	terrain_material v3d.Material
	sun              v3d.Vec3
	terminal         &tui.Context = unsafe { nil }
	clock            time.StopWatch
	keys             termkeys.Keys
	settings         stivsettings.Settings
	menu_open        bool
	plane            Plane
	terrain          Terrain
	scene            v3d.Scene
	frame            v3d.Frame
	pixels           []u8
	screen           stiv.Screen
	columns          int
	rows             int
	combat           Combat
}

fn main() {
	if os.is_atty(0) <= 0 || os.is_atty(1) <= 0 || os.getenv('TERM') == 'dumb' {
		eprintln('Flight requires an interactive terminal on stdin and stdout.')
		exit(1)
	}
	run_flight() or {
		eprintln(err)
		exit(1)
	}
}

fn new_flight(seed u64) !&Flight {
	model := plane_model()
	mut flight := &Flight{
		water_mesh:  sea_mesh()
		model:       model
		enemy_model: enemy_model(model)
		pickup_mesh: v3d.box(v3d.vec3(4.5, 4.5, 4.5))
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
	flight.clock.restart()
}

fn fresh_seed() !u64 {
	return rand.int_u64(u64(0xffffffffffffffff))
}

fn run_flight() ! {
	mut flight := new_flight(fresh_seed()!)!
	flight.terminal = tui.init(
		user_data:        flight
		init_fn:          start
		frame_fn:         draw
		event_fn:         event
		cleanup_fn:       cleanup
		frame_rate:       1_000_000
		window_title:     'V3D Flight'
		hide_cursor:      true
		capture_events:   true
		mouse_enabled:    true
		skip_init_checks: true
	)
	flight.terminal.window_width, flight.terminal.window_height = term.get_terminal_size()
	flight.terminal.run()!
}

fn start(data voidptr) {
	mut flight := unsafe { &Flight(data) }
	flight.keys.start(mut flight.terminal)
	flight.clock = time.new_stopwatch()
}

fn cleanup(data voidptr) {
	mut flight := unsafe { &Flight(data) }
	termkeys.stop(mut flight.terminal)
}

fn event(event &tui.Event, data voidptr) {
	mut flight := unsafe { &Flight(data) }
	if event.typ == .mouse_scroll {
		flight.scroll(event)
		return
	}
	quit, presses := flight.keys.event(event, mut flight.terminal)
	if quit {
		cleanup(data)
		exit(0)
	}
	now := time.sys_mono_now()
	for code in presses {
		flight.key_down(code, now) or {
			cleanup(data)
			eprintln(err)
			exit(1)
		}
	}
}

fn (mut flight Flight) key_down(code tui.KeyCode, now u64) ! {
	if code in [.comma, .escape, .q] {
		if !flight.keys.down(code, now) {
			return
		}
		if code == .q || (code == .escape && !flight.menu_open) {
			termkeys.stop(mut flight.terminal)
			exit(0)
		}
		flight.menu_open = !flight.menu_open
		flight.keys.stop_movement(flight_keys)
		flight.clock.restart()
		return
	}
	if flight.menu_open {
		if code in [._0, ._1, ._2, ._3, ._4, ._5, ._6, ._7, ._8, ._9] && flight.keys.down(code, now) {
			flight.settings.adjust(code)
		}
		return
	}
	if code in [.plus, .equal, .minus] && flight.plane.status == .flying {
		change := if code == .minus { f32(-10) } else { f32(10) }
		flight.plane.throttle = f32(math.clamp(flight.plane.throttle + change, min_cruise_speed,
			max_cruise_speed))
		return
	}
	if code == .r && flight.plane.crashed() && flight.keys.down(code, now) {
		flight.restart(fresh_seed()!)!
	}
	if code in flight_keys && flight.keys.down(code, now) {
		flight.keys.tap(code)
	}
}

fn (mut flight Flight) scroll(event &tui.Event) {
	if flight.menu_open || flight.plane.status != .flying {
		return
	}
	direction := wheel_direction(event)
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

fn wheel_direction(event &tui.Event) tui.Direction {
	mut direction := event.direction
	// V 0.5.2 reports SGR horizontal wheel events as vertical. Read the raw button.
	if event.utf8.starts_with('\x1b[<') {
		button := event.utf8[3..].all_before(';').int()
		direction = match button & 3 {
			0 { tui.Direction.up }
			1 { tui.Direction.down }
			2 { tui.Direction.left }
			else { tui.Direction.right }
		}
	}
	if event.modifiers.has(.shift) && direction in [.up, .down] {
		return if direction == .up { .left } else { .right }
	}
	return direction
}

fn draw(data voidptr) {
	mut flight := unsafe { &Flight(data) }
	flight.draw() or {
		cleanup(data)
		eprintln(err)
		exit(1)
	}
}

fn (mut flight Flight) advance(now u64) {
	dt := f32(math.min(flight.clock.elapsed().seconds(), 0.15))
	flight.clock.restart()
	keys := &flight.keys
	has_gas := flight.combat.gas > 0
	controls := Controls{
		pitch: f32(int(keys.active(.s, now) || keys.active(.j, now) || keys.active(.up, now)) -
			int(keys.active(.w, now) || keys.active(.k, now) || keys.active(.down, now)))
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

fn (mut flight Flight) draw() ! {
	now := time.sys_mono_now()
	if !flight.settings.frame_due(now) {
		return
	}
	if !flight.menu_open {
		flight.advance(now)
	}
	columns := math.min(flight.terminal.window_width - 1, 240)
	total_rows := flight.terminal.window_height
	if columns < 1 || total_rows < 1 {
		time.sleep(10 * time.millisecond)
		return
	}
	footer := if flight.menu_open { stivsettings.menu_rows } else { 2 }
	rows := math.min(math.max(total_rows - footer - 1, 0), 100)
	resized := columns != flight.columns || rows != flight.rows
	if resized {
		flight.screen.invalidate()
		flight.columns, flight.rows = columns, rows
	}
	patch := flight.draw_scene(now)!
	flight.terminal.write('\x1b[?2026h')
	if resized {
		flight.terminal.write('\x1b[2J')
	}
	flight.terminal.write(patch)
	flight.write_hud()
	flight.write_minimap()
	flight.write_footer(total_rows)
	flight.terminal.write('\x1b[?2026l')
	flight.terminal.flush()
}

fn (mut flight Flight) draw_scene(now u64) !string {
	if flight.rows < 1 {
		return ''
	}
	mode := flight.settings.mode()
	cell_width := if mode.is_ascii() { 1 } else { 2 }
	width, height := flight.columns * cell_width, flight.rows * cell_width * 2
	cap := math.max(1.0, math.max(f64(width) / 320, f64(height) / 200))
	scale := f64(flight.settings.scale()) / (100 * cap)
	flight.render(math.max(1, int(width * scale)), math.max(1, int(height * scale)))!
	if !flight.menu_open && flight.plane.speed == boost_speed {
		flight.paint_speed_lines(now)
	}
	return flight.screen.update_at(flight.pixels, flight.frame.width, flight.frame.height, width,
		height, mode, 1)
}

fn (mut flight Flight) write_hud() {
	combat := &flight.combat
	gas := int(math.ceil(combat.gas))
	bar := if flight.columns >= 70 {
		' [' + '#'.repeat(combat.shield) + '-'.repeat(full_shield - combat.shield) + ']'
	} else {
		''
	}
	mut line := 'Shield ${combat.shield}/10${bar}  Gas ${gas}/10  Bullets ${combat.ammo}  Score ${combat.score}  Lives ${combat.lives}'
	if line.len > flight.columns {
		line = 'S ${combat.shield}/10 G ${gas}/10 B ${combat.ammo} Score ${combat.score} Lives ${combat.lives}'
	}
	flight.status_line(1, line)
}

fn (mut flight Flight) write_footer(total_rows int) {
	first := flight.rows + 2
	if first > total_rows {
		return
	}
	if flight.menu_open {
		flight.status_line(first, 'Graphics settings  (, or Esc to close)')
		lines := flight.settings.lines()
		for i in 0 .. math.min(lines.len, total_rows - first) {
			flight.status_line(first + i + 1, lines[i])
		}
		return
	}
	if flight.combat.lives == 0 {
		flight.status_line(first, 'GAME OVER  Final score ${flight.combat.score}  R new game')
		if first < total_rows {
			flight.status_line(first + 1, '')
		}
		return
	}
	mut status := match flight.plane.status {
		.sea_crash { 'CRASHED INTO THE SEA  R restart' }
		.terrain_crash { 'CRASHED INTO TERRAIN  R restart' }
		.shot_down { 'SHOT DOWN  R restart' }
		.midair_crash { 'MIDAIR COLLISION  R restart' }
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
	flight.status_line(first, 'Altitude ${math.max(0, int(flight.plane.position.y))} m  Speed ${int(flight.plane.speed)} m/s  ${status}')
	if first < total_rows {
		flight.status_line(first + 1, 'S/J climb  W/K dive  A/D turn  H/L bank  F/P fire  +/- speed  Space boost  , graphics  Q quit')
	}
}

fn (mut flight Flight) status_line(row int, text string) {
	flight.terminal.set_cursor_position(1, row)
	flight.terminal.write(text[..math.min(text.len, flight.columns)])
	flight.terminal.write('\x1b[K')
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
	flight.frame.render_with_options(&flight.scene, camera, options)!
	if flight.combat.tracers.len > 0 {
		flight.draw_tracers()
		flight.frame.finish(options.post_process)
	}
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
