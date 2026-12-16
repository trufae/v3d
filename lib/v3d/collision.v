module v3d

import math

const contact_clearance = 0.0001
const sweep_tolerance = 8 * math.epsilon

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
	transform := obj.transform
	world := if obj.world.composed {
		obj.world.bounds(local)
	} else if transform.rotation == (Vec3{}) && transform.scale_xyz == vec3(1, 1, 1) {
		if transform.scale == 1 {
			Aabb{local.min + transform.position, local.max + transform.position}
		} else {
			a := scaled_corner(local.min, transform)
			b := scaled_corner(local.max, transform)
			if transform.scale < 0 { Aabb{b, a} } else { Aabb{a, b} }
		}
	} else {
		transform.pose().bounds(local)
	}
	if world.valid() {
		return world
	}
	return none
}

fn scaled_corner(point Vec3, transform Transform) Vec3 {
	return vec3(f32(f64(point.x) * transform.scale + transform.position.x),
		f32(f64(point.y) * transform.scale + transform.position.y),
		f32(f64(point.z) * transform.scale + transform.position.z))
}

pub struct Collision {
pub:
	object_id      u32
	fraction       f32 // Position along the requested displacement, from 0 to 1.
	normal         Vec3
	started_inside bool
}

struct SweepPath {
	start   [3]f64
	delta   [3]f64
	inverse [3]f64 // Zero means the axis is stationary.
	half    [3]f64
	min     [3]f64
	max     [3]f64
}

fn sweep_path(start Vec3, delta Vec3, half Vec3) SweepPath {
	origin := [f64(start.x), f64(start.y), f64(start.z)]!
	distance := [f64(delta.x), f64(delta.y), f64(delta.z)]!
	extents := [f64(half.x), f64(half.y), f64(half.z)]!
	mut inverse := [3]f64{}
	mut low, mut high := [3]f64{}, [3]f64{}
	for axis in 0 .. 3 {
		d := distance[axis]
		if d != 0 {
			inverse[axis] = 1 / d
		}
		low[axis] = origin[axis] + math.min(d, 0.0) - extents[axis]
		high[axis] = origin[axis] + math.max(d, 0.0) + extents[axis]
	}
	return SweepPath{origin, distance, inverse, extents, low, high}
}

struct SweepContact {
	object_id u32
	fraction  f64
	normal    Vec3
mut:
	axes u8
}

fn (hit SweepContact) collision() Collision {
	return Collision{hit.object_id, f32(hit.fraction), hit.normal, hit.axes == 0}
}

fn (path &SweepPath) contact(box Aabb, id u32) ?SweepContact {
	// Reject boxes outside the swept volume before computing slab times.
	if box.max.x < path.min[0] || box.min.x > path.max[0] || box.max.y < path.min[1]
		|| box.min.y > path.max[1] || box.max.z < path.min[2] || box.min.z > path.max[2] {
		return none
	}
	return path.clip_box(box, id, false)
}

fn same_sweep_time(a f64, b f64) bool {
	return math.abs(a - b) <= sweep_tolerance * math.max(math.abs(a), math.abs(b))
}

fn (path &SweepPath) clip_box(box Aabb, id u32, divide bool) ?SweepContact {
	low := [f64(box.min.x), f64(box.min.y), f64(box.min.z)]!
	high := [f64(box.max.x), f64(box.max.y), f64(box.max.z)]!
	mut enter, mut leave := -1.0, 2.0
	mut entry_axis := 0
	for axis in 0 .. 3 {
		start := path.start[axis]
		lower := (low[axis] - start) - path.half[axis]
		upper := (high[axis] - start) + path.half[axis]
		inverse := path.inverse[axis]
		if inverse == 0 {
			if lower >= 0 || upper <= 0 {
				return none
			}
			continue
		}
		near_face, far_face := if inverse > 0 { lower, upper } else { upper, lower }
		first, last := if divide {
			near_face / path.delta[axis], far_face / path.delta[axis]
		} else {
			near_face * inverse, far_face * inverse
		}
		if first > enter {
			enter = first
			entry_axis = axis
		}
		leave = math.min(leave, last)
		if leave <= 0 || enter > 1 + sweep_tolerance {
			return none
		}
		if enter >= leave {
			if !divide && same_sweep_time(enter, leave) {
				return path.clip_box(box, id, true)
			}
			return none
		}
	}
	if enter < 0 {
		return SweepContact{ object_id: id }
	}
	// Resolve grazes and endpoint contacts without rounding from the reciprocal.
	if !divide && (same_sweep_time(enter, leave) || same_sweep_time(enter, 1.0)) {
		return path.clip_box(box, id, true)
	}
	if enter > 1 {
		return none
	}
	sign := if path.inverse[entry_axis] > 0 { f32(-1) } else { f32(1) }
	normal := match entry_axis {
		0 { vec3(sign, 0, 0) }
		1 { vec3(0, sign, 0) }
		else { vec3(0, 0, sign) }
	}
	return SweepContact{id, enter, normal, u8(1) << entry_axis}
}

// sweep returns the first contact for a moving axis-aligned box, or a point with zero extents.
pub fn (s &Scene) sweep(start Vec3, displacement Vec3, half_extents Vec3) ?Collision {
	if !start.finite() || !displacement.finite() || !valid_extents(half_extents) {
		return none
	}
	hit := s.first_contact(sweep_path(start, displacement, half_extents)) or { return none }
	return hit.collision()
}

fn (s &Scene) first_contact(path SweepPath) ?SweepContact {
	if s.parents.len > 0 {
		resolved := s.world_scene() or { return none }
		return resolved.first_contact(path)
	}
	mut nearest := SweepContact{ fraction: 2 }
	for i in 0 .. s.objects.len {
		obj := &s.objects[i]
		world := obj.collision_bounds() or { continue }
		mut hit := path.contact(world, obj.id) or { continue }
		if hit.axes == 0 {
			return hit
		}
		simultaneous := same_sweep_time(hit.fraction, nearest.fraction)
		if hit.fraction < nearest.fraction {
			if simultaneous {
				hit.axes |= nearest.axes
			}
			nearest = hit
		} else if simultaneous {
			nearest.axes |= hit.axes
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
	// Each iteration removes motion along at least one world axis.
	for _ in 0 .. 3 {
		hit := s.first_contact(sweep_path(camera.position, delta, half_extents)) or {
			camera.position = camera.position + delta
			break
		}
		if first == none {
			first = hit.collision()
		}
		if hit.axes == 0 {
			break
		}
		block_x, block_y, block_z := hit.axes & 1 != 0, hit.axes & 2 != 0, hit.axes & 4 != 0
		x_speed := if block_x { math.abs(delta.x) } else { math.max_f32 }
		y_speed := if block_y { math.abs(delta.y) } else { math.max_f32 }
		z_speed := if block_z { math.abs(delta.z) } else { math.max_f32 }
		slowest := math.min(x_speed, math.min(y_speed, z_speed))
		advance := math.max(0.0, hit.fraction - contact_clearance / slowest)
		start := camera.position
		camera.position = vec3(contact_coordinate(start.x, delta.x, advance, block_x),
			contact_coordinate(start.y, delta.y, advance, block_y),
			contact_coordinate(start.z, delta.z, advance, block_z))
		remaining := 1 - advance
		delta = vec3(if block_x { f32(0) } else { f32(delta.x * remaining) },
			if block_y { f32(0) } else { f32(delta.y * remaining) },
			if block_z { f32(0) } else { f32(delta.z * remaining) })
		if delta == (Vec3{}) {
			break
		}
	}
	return first
}

fn contact_coordinate(start f32, delta f32, fraction f64, blocked bool) f32 {
	point := f64(start) + f64(delta) * fraction
	rounded := f32(point)
	// Round toward the starting side when the result would erase the clearance.
	if blocked && rounded != start && ((delta > 0 && rounded >= point) || (delta < 0 && rounded <= point)) {
		return math.nextafter32(rounded, start)
	}
	return rounded
}

fn valid_extents(half Vec3) bool {
	return half.finite() && half.x >= 0 && half.y >= 0 && half.z >= 0
}
