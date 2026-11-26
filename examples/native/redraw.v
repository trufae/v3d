module main

enum Paint {
	skip
	present
	render
}

struct Redraw {
mut:
	scene_dirty  bool = true
	window_dirty bool
	hidden       bool
}

fn (mut r Redraw) next() Paint {
	if r.hidden {
		return .skip
	}
	if r.scene_dirty {
		r.scene_dirty = false
		r.window_dirty = false
		return .render
	}
	if r.window_dirty {
		r.window_dirty = false
		return .present
	}
	return .skip
}
