module main

import math
import time
import v3d

struct BenchmarkView {
	camera v3d.Camera
	t      f32
	gate   f32
}

fn benchmark_views(level &Level) []BenchmarkView {
	mut views := []BenchmarkView{}
	for i, room in level.rooms {
		for heading in 0 .. 8 {
			yaw := f32(heading) * f32(math.pi / 4) + f32(i % 3) * 0.09
			mut camera := room_camera(room, yaw)
			camera.move_local(v3d.vec3(0.48, 0, 0.65))
			views << BenchmarkView{camera, f32(views.len) / 30, f32(heading % 3) / 2}
		}
	}
	// Include a view just inside the near plane of each doorway to exercise clipping.
	for room in level.rooms {
		for side, neighbor in room.neighbors {
			if neighbor < 0 {
				continue
			}
			mut camera := room_camera(room, f32(side) * f32(math.pi / 2))
			camera.position = room.edge(side, 0, room.floor + eye_height) - camera.forward().scale(0.02)
			views << BenchmarkView{camera, f32(views.len) / 30, 0.8}
		}
	}
	return views
}

fn (mut game Game) set_benchmark_view(view BenchmarkView) {
	game.camera = view.camera
	game.elapsed = view.t
	for mut gate in game.level.gates {
		gate.open = view.gate
	}
}

fn benchmark(frames int) ! {
	mut game := new_game(render_width, render_height)!
	views := benchmark_views(&game.level)
	mut expected := []u8{len: game.frame.rgb().len}
	for linear in [false, true] {
		game.linear = linear
		filter := if linear { 'bilinear' } else { 'nearest' }
		for i, view in views {
			game.set_benchmark_view(view)
			game.render(false)!
			copy(mut expected, game.frame.rgb())
			game.render(true)!
			if expected != game.frame.rgb() {
				return error('${filter}: portal culling changed the rendered frame at view ${i}')
			}
		}
		println('${filter}: verified identical RGB at ${views.len} viewpoints')
		mut results := [2]BenchResult{}
		for i in 0 .. frames {
			game.set_benchmark_view(views[i % views.len])
			// Alternate the order so each mode gets the first render equally often.
			for mode in [i % 2, 1 - i % 2] {
				timer := time.new_stopwatch()
				submission := game.render(mode == 1)!
				results[mode].elapsed += timer.elapsed()
				results[mode].rooms += submission.rooms
				results[mode].triangles += submission.triangles
			}
		}
		for i, result in results {
			mode := if i == 0 { 'full' } else { 'portals' }
			ms := f64(result.elapsed) / time.millisecond / frames
			println('${filter:-8} ${mode:-7} ${ms:6.2f} ms/frame  ${f64(result.rooms) / frames:5.1f} rooms  ${f64(result.triangles) / frames:6.1f} triangles')
		}
	}
}

struct BenchResult {
mut:
	elapsed   time.Duration
	rooms     int
	triangles int
}
