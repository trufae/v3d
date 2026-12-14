module main

import math
import v3d

struct Submission {
mut:
	rooms     int
	triangles int
}

struct Game {
mut:
	level      Level
	camera     v3d.Camera
	frame      v3d.Frame
	scene      v3d.Scene
	visibility Visibility
	elapsed    f32
	collected  int
	finished   bool
	linear     bool
}

fn new_game(width int, height int) !Game {
	level := new_level()!
	return Game{
		level:      level
		camera:     room_camera(level.rooms[level.start], 0)
		frame:      v3d.new_frame(width, height)!
		scene:      v3d.Scene{
			background: v3d.color(0.004, 0.009, 0.013)
			fog:        v3d.Fog{
				color:   v3d.color(0.018, 0.029, 0.038)
				density: 0.037
			}
		}
		visibility: Visibility{
			spans: []Span{len: level.rooms.len}
			queue: []int{cap: level.rooms.len}
		}
	}
}

fn room_camera(room Room, yaw f32) v3d.Camera {
	mut camera := v3d.Camera{
		position: room.center() + v3d.vec3(0, eye_height, 0)
		lens:     v3d.Lens{ fov: 63, near: 0.04, far: 60 }
	}
	camera.turn(yaw, 0)
	return camera
}

fn (mut game Game) advance(strafe f32, forward f32, turn f32, seconds f32) {
	dt := f32(math.clamp(seconds, 0, 0.05))
	game.elapsed += dt
	game.camera.turn(turn * f32(2.2) * dt, 0)
	speed := f32(3.8) * dt / math.max(f32(1), math.sqrtf(strafe * strafe + forward * forward))
	delta := game.camera.local_delta(v3d.vec3(strafe * speed, 0, forward * speed))

	for mut gate in game.level.gates {
		if gate.exit {
			if game.collected == game.level.relays.len {
				gate.open = math.min(f32(1), gate.open + dt * f32(1.6))
			}
		} else {
			near := horizontal_distance(game.camera.position, gate.center) < 2.2
			direction := if near { f32(1) } else { f32(-1) }
			gate.open = math.clamp(gate.open + direction * dt * 1.6, f32(0), f32(1))
		}
	}
	for step in [v3d.vec3(delta.x, 0, 0), v3d.vec3(0, 0, delta.z)]! {
		point := game.camera.position + step
		if game.level.fits(point) {
			game.camera.position = point
		}
	}
	room := game.level.room_at(game.camera.position)
	target := game.level.rooms[room].floor + eye_height
	rise := (target - game.camera.position.y) * math.min(f32(1), dt * f32(15))
	game.camera.position = game.camera.position + v3d.vec3(0, rise, 0)
	for mut relay in game.level.relays {
		if !relay.collected && room == relay.room && horizontal_distance(game.camera.position, relay.center) < 0.78 {
			relay.collected = true
			game.collected++
		}
	}
	game.finished = game.finished || (room == game.level.exit
		&& horizontal_distance(game.camera.position, game.level.rooms[room].center()) < 0.9)
}

fn (mut game Game) render(cull bool) !Submission {
	start := game.level.room_at(game.camera.position)
	use_portals := cull && start >= 0
	if use_portals {
		limit := f32(game.frame.width) / game.frame.height * math.tanf(game.camera.lens.fov * f32(math.pi / 360))
		game.visibility.propagate(game.level.rooms, start, game.camera, limit)
	}
	game.scene.objects.clear()
	mut submission := Submission{}
	for i, room in game.level.rooms {
		if !use_portals || game.visibility.includes(i) {
			game.scene.objects << room.objects
			submission.rooms++
		}
	}
	for wall in game.level.partitions {
		if !use_portals || game.visibility.includes(wall.a) || game.visibility.includes(wall.b) {
			game.scene.objects << wall.wall
			game.scene.objects << wall.frame
		}
	}
	for gate in game.level.gates {
		if !use_portals || game.visibility.includes(gate.a) || game.visibility.includes(gate.b) {
			mut object := gate.barrier
			object.transform.position = gate.center + v3d.vec3(0, gate.open * gate.height, 0)
			game.scene.objects << object
		}
	}
	for relay in game.level.relays {
		if relay.collected || (use_portals && !game.visibility.includes(relay.room)) {
			continue
		}
		mut object := relay.object
		object.transform.position = relay.center + v3d.vec3(0, 0.11 * math.sinf(game.elapsed * 3), 0)
		object.transform.rotation = v3d.vec3(0, game.elapsed * 1.5, 0)
		game.scene.objects << object
	}
	for object in game.scene.objects {
		submission.triangles += object.mesh.triangles.len
	}
	game.frame.render_with_options(&game.scene, game.camera, v3d.RenderOptions{
		bump_mapping:      false
		reflections:       false
		bilinear_textures: game.linear
	})!
	return submission
}
