module main

fn test_spawn_and_respawn_have_three_seconds_of_clear_terrain_at_boost_speed() {
	for seed in [u64(0), 1, 2, 9, 17, 23, 43, 57, 75, 87, 123, 456, 2049, 9216, 65535,
		0xfedcba9876543210] {
		terrain := Terrain{ seed: seed }
		starts := [spawn_plane(&terrain, ChunkCoord{}, seed),
			spawn_plane(&terrain, ChunkCoord{-7, 11}, seed + 23)]
		for takeoff in starts {
			mut plane := takeoff
			for _ in 0 .. 30 {
				plane.advance(Controls{ boost: true }, 0.1, &terrain)
				assert plane.status == .flying, 'seed ${seed}, takeoff ${takeoff.chunk}, position ${plane.position}'
			}
		}
	}
}
