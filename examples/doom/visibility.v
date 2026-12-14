module main

import math
import v3d

struct Span {
	left  f32 = 1e6
	right f32 = -1e6
}

struct Visibility {
mut:
	spans []Span
	queue []int
}

// propagate intersects each room's horizontal view with its doorways. A room can
// be reached more than once, so retain the union's bounding interval. Ignoring
// height and filling gaps between intervals can only submit extra rooms.
fn (mut visibility Visibility) propagate(rooms []Room, start int, camera v3d.Camera, limit f32) {
	for i in 0 .. visibility.spans.len {
		visibility.spans[i] = Span{}
	}
	visibility.queue.clear()
	visibility.spans[start] = Span{-limit, limit}
	visibility.queue << start
	forward, right := camera.forward(), camera.right()
	mut head := 0
	for head < visibility.queue.len {
		index := visibility.queue[head]
		head++
		room, span := rooms[index], visibility.spans[index]
		for side, neighbor in room.neighbors {
			if neighbor < 0 {
				continue
			}
			old := visibility.spans[neighbor]
			if old.left <= span.left && old.right >= span.right {
				continue
			}
			a := room.edge(side, -half_opening, camera.position.y) - camera.position
			b := room.edge(side, half_opening, camera.position.y) - camera.position
			za, zb := a.dot(forward), b.dot(forward)
			if za < 0 && zb < 0 {
				continue
			}
			mut left, mut rightmost := span.left, span.right
			// A doorway crossing the eye plane is retained conservatively.
			if za > camera.lens.near && zb > camera.lens.near {
				xa, xb := a.dot(right) / za, b.dot(right) / zb
				left = math.max(left, math.min(xa, xb) - 0.0001)
				rightmost = math.min(rightmost, math.max(xa, xb) + 0.0001)
			}
			if left <= rightmost && (left < old.left || rightmost > old.right) {
				visibility.spans[neighbor] = Span{math.min(left, old.left), math.max(rightmost, old.right)}
				visibility.queue << neighbor
			}
		}
	}
}

fn (visibility &Visibility) includes(index int) bool {
	span := visibility.spans[index]
	return span.left <= span.right
}
