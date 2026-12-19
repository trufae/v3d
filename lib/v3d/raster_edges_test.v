module v3d

fn test_edge_grid_covers_maximum_viewport_without_overflow() {
	side := f32(max_dimension)
	a := edge_point(Projection{})
	b := edge_point(Projection{side, 0, 1})
	c := edge_point(Projection{0, side, 1})
	assert i64(max_dimension) * edge_scale <= i64(1) << 26
	expected := i64(max_dimension) * max_dimension * edge_scale * edge_scale
	assert i64(grid_edge(a, b, c)) == -expected
	assert i64(grid_edge(b, a, c)) == expected
	assert grid_edge(a, a, c) == 0
}

fn test_edge_steps_match_direct_grid_evaluation_at_tile_boundaries() {
	a := snap_projection(Projection{0.1234, 2.98, 1}, 99, 67)
	b := snap_projection(Projection{96.76, 63.18, 1}, 99, 67)
	c := snap_projection(Projection{20.5, 65.5, 1}, 99, 67)
	for reverse in [false, true] {
		p, q := if reverse { b, a } else { a, b }
		u, v, w := edge_point(p), edge_point(q), edge_point(c)
		area := grid_edge(u, v, w)
		sign := if area < 0 { EdgeNumber(-1) } else { EdgeNumber(1) }
		mut steps := edge_steps(p, q, c, 1 / (f32(area) * edge_unit), 3, 5)
		for y in 5 .. 67 {
			mut row := steps.row.advance(steps.dy)
			for x in 3 .. 99 {
				at := edge_point(Projection{f32(x) + 0.5, f32(y) + 0.5, 1})
				sample := row.advance(steps.dx)
				assert sample.a == sign * grid_edge(v, w, at)
				assert sample.b == sign * grid_edge(w, u, at)
				assert sample.c == sign * grid_edge(u, v, at)
				assert sample.a + sample.b + sample.c == sign * area
				if x % tile_size == 0 && y % tile_size == 0 {
					tile := edge_steps(p, q, c, 1 / (f32(area) * edge_unit), x, y)
					assert tile.row == sample
				}
			}
		}
	}
}
