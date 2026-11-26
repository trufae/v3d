module v3d

import math

pub struct Aabb {
pub:
	min Vec3
	max Vec3
}

pub fn aabb(a Vec3, b Vec3) Aabb {
	return Aabb{a.min(b), a.max(b)}
}

// overlaps reports a volume intersection. Boxes that only touch do not overlap.
pub fn (a Aabb) overlaps(b Aabb) bool {
	return a.valid() && b.valid() && a.min.x < b.max.x && a.max.x > b.min.x
		&& a.min.y < b.max.y && a.max.y > b.min.y && a.min.z < b.max.z && a.max.z > b.min.z
}

fn (a Aabb) valid() bool {
	return a.min.finite() && a.max.finite() && a.min.x < a.max.x && a.min.y < a.max.y && a.min.z < a.max.z
}

// collision_bounds returns the object's collider as a world-space AABB.
pub fn (obj &Object) collision_bounds() ?Aabb {
	local := obj.collider or { return none }
	if !local.valid() {
		return none
	}
	world := obj.transform.pose().bounds(local)
	if world.valid() {
		return world
	}
	return none
}

pub struct Collision {
pub:
	object_id      u32
	fraction       f32 // Position along the requested displacement, from 0 to 1.
	normal         Vec3
	started_inside bool
}

struct Slab {
	min   f32
	max   f32
	start f32
	delta f32
	axis  Vec3
}

fn sweep_box(box Aabb, start Vec3, delta Vec3, id u32) ?Collision {
	if !box.valid() {
		return none
	}
	slabs := [Slab{box.min.x, box.max.x, start.x, delta.x, vec3(1, 0, 0)},
		Slab{box.min.y, box.max.y, start.y, delta.y, vec3(0, 1, 0)},
		Slab{box.min.z, box.max.z, start.z, delta.z, vec3(0, 0, 1)}]!
	mut enter, mut leave := -math.inf(1), math.inf(1)
	mut normal := Vec3{}
	for slab in slabs {
		if slab.delta == 0 {
			if slab.start <= slab.min || slab.start >= slab.max {
				return none
			}
			continue
		}
		a := (f64(slab.min) - slab.start) / slab.delta
		b := (f64(slab.max) - slab.start) / slab.delta
		first := math.min(a, b)
		if first > enter {
			enter = first
			normal = if a < b { slab.axis.scale(-1) } else { slab.axis }
		}
		leave = math.min(leave, math.max(a, b))
	}
	if enter >= leave || leave <= 0 || enter > 1 {
		return none
	}
	if enter < 0 {
		return Collision{ object_id: id, started_inside: true }
	}
	return Collision{ object_id: id, fraction: f32(enter), normal: normal }
}

// sweep returns the first contact for a moving axis-aligned box, or a point with zero extents.
pub fn (s &Scene) sweep(start Vec3, displacement Vec3, half_extents Vec3) ?Collision {
	if !start.finite() || !displacement.finite() || !valid_extents(half_extents) {
		return none
	}
	mut nearest := Collision{ fraction: 2 }
	for obj in s.objects {
		world := obj.collision_bounds() or { continue }
		expanded := Aabb{world.min - half_extents, world.max + half_extents}
		hit := sweep_box(expanded, start, displacement, obj.id) or { continue }
		if hit.started_inside {
			return hit
		}
		if hit.fraction < nearest.fraction {
			nearest = hit
		}
	}
	if nearest.fraction <= 1 {
		return nearest
	}
	return none
}

// move_camera sweeps the camera's world-aligned body and slides along contacts.
// Movement is local to the camera. Initial overlaps are reported without moving.
pub fn (s &Scene) move_camera(mut camera Camera, movement Vec3, half_extents Vec3) ?Collision {
	mut delta := camera.local_delta(movement)
	if !delta.finite() || !camera.position.finite() || !valid_extents(half_extents) {
		return none
	}
	mut first := ?Collision(none)
	// Each contact removes motion along one of the three world axes.
	for _ in 0 .. 3 {
		hit := s.sweep(camera.position, delta, half_extents) or {
			camera.position = camera.position + delta
			break
		}
		if first == none {
			first = hit
		}
		if hit.started_inside {
			break
		}
		normal_speed := delta.dot(hit.normal)
		// Leave a small clearance to absorb rounding at the contact plane.
		advance := math.max(f32(0), hit.fraction - 0.0001 / math.abs(normal_speed))
		camera.position = camera.position + delta.scale(advance)
		delta = (delta - hit.normal.scale(normal_speed)).scale(1 - advance)
	}
	return first
}

fn valid_extents(half Vec3) bool {
	return half.finite() && half.x >= 0 && half.y >= 0 && half.z >= 0
}
