module main

import v3d

fn test_walker_can_collect_each_relay_and_reach_the_exit() {
	mut game := new_game(64, 40) or { panic(err) }
	for _ in 0 .. 20 {
		game.advance(-1, 0, 0, 0.05)
	}
	for _ in 0 .. 20 {
		game.advance(0, -1, 0, 0.05)
	}
	assert game.level.room_at(game.camera.position) == game.level.start
	assert game.level.gates[1].open == 0
	assert !game.finished
	walk_to(mut game, game.level.rooms[game.level.start].center())

	route := [
		[3, 6]!,
		[3, 5]!,
		[2, 5]!,
		[2, 4]!,
		[2, 3]!,
		[2, 2]!,
		[2, 1]!,
		[2, 0]!,
		[2, 1]!,
		[2, 2]!,
		[2, 3]!,
		[3, 3]!,
		[4, 3]!,
		[4, 2]!,
		[4, 1]!,
		[5, 1]!,
		[5, 0]!,
		[5, 1]!,
		[4, 1]!,
		[4, 2]!,
		[4, 3]!,
		[4, 4]!,
		[4, 5]!,
		[5, 5]!,
		[5, 6]!,
		[5, 7]!,
		[5, 6]!,
		[5, 5]!,
		[4, 5]!,
		[3, 5]!,
		[3, 6]!,
		[3, 7]!,
		[3, 8]!,
	]
	for cell in route {
		room := game.level.cell(cell[0], cell[1])
		assert room >= 0
		walk_to(mut game, game.level.rooms[room].center())
		assert game.level.room_at(game.camera.position) == room
	}
	assert game.collected == game.level.relays.len
	assert game.level.gates[1].open == 1
	assert game.finished
}

fn walk_to(mut game Game, target v3d.Vec3) {
	dt := f32(0.04)
	for _ in 0 .. 52 {
		delta := target - game.camera.position
		distance := horizontal_distance(game.camera.position, target)
		if distance < 0.1 {
			return
		}
		game.advance(delta.x / distance, -delta.z / distance, 0, dt)
	}
	assert false, 'unable to reach ${target} from ${game.camera.position}'
}
