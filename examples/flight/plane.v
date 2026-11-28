module main

import math
import v3d

const cruise_speed = f32(70)
const min_cruise_speed = f32(40)
const max_cruise_speed = f32(120)
const boost_speed = f32(170)
const glide_speed = f32(45)
const turn_rate = f32(0.9)
const max_bank = f32(0.95)
const yaw_bank_factor = f32(0.55)
const bank_turn_factor = f32(0.55)
const turn_assist = yaw_bank_factor * max_bank * bank_turn_factor
const max_level_rate = f32(0.88)
const service_ceiling = f32(320)
const stall_drop = f32(45)
const nose = v3d.Vec3{0, 0, -3.6}
const tail = v3d.Vec3{0, 0.04, 3.25}
const belly = v3d.Vec3{0, -0.46, -0.9}
const left_tip = v3d.Vec3{-5.3, 0.13, 0.02}
const right_tip = v3d.Vec3{5.3, 0.13, 0.02}
const left_trailing_tip = v3d.Vec3{-4.9, 0.13, 0.82}
const right_trailing_tip = v3d.Vec3{4.9, 0.13, 0.82}
const left_wing_bottom = v3d.Vec3{-4.9, -0.24, 0.82}
const right_wing_bottom = v3d.Vec3{4.9, -0.24, 0.82}
const wing_root_bottom = v3d.Vec3{0, -0.25, 1.24}
const fin_top = v3d.Vec3{0, 1.35, 2.63}
const contact_points = [nose, tail, belly, left_tip, right_tip, left_wing_bottom, right_wing_bottom,
	wing_root_bottom, fin_top, v3d.Vec3{-1.8, 0.13, 2.38}, v3d.Vec3{1.8, 0.13, 2.38}, v3d.Vec3{}]!

struct Controls {
	pitch f32
	yaw   f32
	roll  f32
	boost bool
	glide bool
}

enum FlightStatus {
	flying
	stalled
	sea_crash
	terrain_crash
	shot_down
	midair_crash
}

struct Impact {
	status   FlightStatus
	position v3d.Vec3
}

struct Plane {
mut:
	chunk      ChunkCoord
	position   v3d.Vec3
	heading    f32
	pitch      f32
	pitch_rate f32
	bank       f32
	speed      f32 = cruise_speed
	throttle   f32 = cruise_speed
	status     FlightStatus
	crash_at   v3d.Vec3
	crash_age  f32
}

fn (plane &Plane) forward() v3d.Vec3 {
	level := math.cosf(plane.pitch)
	return v3d.vec3(math.sinf(plane.heading) * level, math.sinf(plane.pitch),
		-math.cosf(plane.heading) * level)
}

fn (mut plane Plane) advance(controls Controls, seconds f32, terrain &Terrain) {
	if plane.crashed() {
		plane.crash_age += seconds
		return
	}
	// Check contacts along the travel path, including during a long boost frame.
	steps := math.max(1, int(math.ceil(seconds * boost_speed / 5)))
	dt := seconds / f32(steps)
	for _ in 0 .. steps {
		plane.move(controls, dt, terrain)
		if impact := plane.impact(terrain) {
			plane.crash(impact)
			return
		}
	}
}

fn (mut plane Plane) move(controls Controls, dt f32, terrain &Terrain) {
	if plane.status == .flying {
		plane.speed = if controls.glide {
			glide_speed
		} else if controls.boost {
			boost_speed
		} else {
			plane.throttle
		}
		response := math.min(dt * 5, 1)
		bank_target := f32(math.clamp(controls.roll + yaw_bank_factor * controls.yaw, -1, 1)) * max_bank
		plane.bank = mix(plane.bank, bank_target, response)
		turn := (controls.yaw * turn_rate + plane.bank * bank_turn_factor) * dt
		plane.heading = f32(math.fmod(plane.heading + turn, 2 * math.pi))
		pitch_input := if controls.glide { f32(0) } else { controls.pitch }
		if pitch_input != 0 {
			// Match the immediate yaw input and the extra turn gained as the plane banks.
			assist := f32(math.clamp(plane.pitch_rate, -turn_assist, turn_assist))
			plane.pitch_rate = mix(assist, pitch_input * turn_assist, response)
		} else {
			level := if controls.glide {
				-0.17 + math.min(controls.pitch, f32(0)) * 0.24
			} else {
				f32(0)
			}
			rate := f32(math.clamp((level - plane.pitch) * 2, -max_level_rate, max_level_rate))
			plane.pitch_rate = mix(plane.pitch_rate, rate, f32(1 - math.exp(-4 * dt)))
		}
		plane.pitch = wrap_angle(plane.pitch + (pitch_input * turn_rate + plane.pitch_rate) * dt)
	}
	mut next := plane.position + plane.velocity(terrain).scale(dt)
	if plane.status == .flying && next.y >= service_ceiling {
		next = v3d.vec3(next.x, service_ceiling, next.z)
		plane.status = .stalled
		plane.speed = cruise_speed
		plane.bank = 0
		plane.pitch = -0.52
		plane.pitch_rate = 0
	} else if plane.status == .stalled && next.y <= service_ceiling - stall_drop {
		next = v3d.vec3(next.x, service_ceiling - stall_drop, next.z)
		plane.status = .flying
		plane.pitch = 0
	}
	plane.chunk, plane.position = rebase(plane.chunk, next)
}

fn wrap_angle(angle f32) f32 {
	return f32(math.atan2(math.sinf(angle), math.cosf(angle)))
}

fn (plane &Plane) velocity(terrain &Terrain) v3d.Vec3 {
	velocity := plane.forward().scale(plane.speed)
	if plane.status != .flying || velocity.y >= 0 || plane.position.y >= 65
		|| terrain.ground_at(plane.chunk, plane.position) > 0 {
		return velocity
	}
	// Slow the descent near sea level without limiting the aircraft's rotation.
	sink_speed := 4 + math.max(0, plane.position.y) * 0.5
	return v3d.vec3(velocity.x, math.max(velocity.y, -sink_speed), velocity.z)
}

fn (plane &Plane) crashed() bool {
	return plane.status in [.sea_crash, .terrain_crash, .shot_down, .midair_crash]
}

fn (mut plane Plane) crash(impact Impact) {
	plane.status = impact.status
	plane.crash_at = impact.position
	plane.speed = 0
}

fn (plane &Plane) collision_extent() v3d.Vec3 {
	orientation := plane.orientation()
	mut extent := v3d.Vec3{}
	for point in contact_points {
		v := orientation.rotate(point)
		extent = v3d.vec3(math.max(extent.x, math.abs(v.x)), math.max(extent.y, math.abs(v.y)),
			math.max(extent.z, math.abs(v.z)))
	}
	return extent
}

fn (plane &Plane) impact(terrain &Terrain) ?Impact {
	orientation := plane.orientation()
	for point in contact_points {
		world := plane.position + orientation.rotate(point)
		chunk, local := rebase(plane.chunk, world)
		ground := terrain.ground_at(chunk, local)
		if ground > 0 && local.y <= ground {
			return Impact{.terrain_crash, v3d.vec3(world.x, ground, world.z)}
		}
		if local.y <= 0 {
			return Impact{.sea_crash, v3d.vec3(world.x, 0, world.z)}
		}
	}
	return none
}

// Keep the plane and camera in small floating-point coordinates as they travel.
fn rebase(origin ChunkCoord, position v3d.Vec3) (ChunkCoord, v3d.Vec3) {
	x := i64(math.floor(f64(position.x) / chunk_size))
	z := i64(math.floor(f64(position.z) / chunk_size))
	return ChunkCoord{origin.x + x, origin.z + z}, v3d.vec3(position.x - f32(x) * chunk_size,
		position.y, position.z - f32(z) * chunk_size)
}

fn (plane &Plane) chase_camera(terrain &Terrain) v3d.Camera {
	horizontal := v3d.vec3(math.sinf(plane.heading), 0, -math.cosf(plane.heading))
	forward := plane.forward()
	right := v3d.vec3(math.cosf(plane.heading), 0, math.sinf(plane.heading))
	mut up := right.cross(forward)
	ground := terrain.ground_at(plane.chunk, plane.position)
	water := 1 - smooth(f32(math.clamp(ground / 27, 0, 1)))
	approach := if plane.crashed() {
		f32(0)
	} else {
		upright := smooth(f32(math.clamp((0.72 - math.abs(plane.pitch)) / 0.72, 0, 1)))
		water * upright * smooth(f32(math.clamp((104 - plane.position.y) / 48, 0, 1)))
	}
	mut eye := plane.position - forward.scale(9) + up.scale(4.5)
	mut target := plane.position + forward.scale(25) - up.scale(3)
	if plane.crashed() {
		up = v3d.vec3(0, 1, 0)
		eye = plane.crash_at - horizontal.scale(24) + v3d.vec3(0, 10, 0)
		target = plane.crash_at + v3d.vec3(0, 7, 0)
	}
	chunk, local := rebase(plane.chunk, eye)
	height := math.max(eye.y, math.max(0, terrain.ground_at(chunk, local)) + 5)
	mut fov := f32(64)
	if approach > 0 {
		// Fit the horizon and reflection, widening the lens only when needed.
		distance := (plane.position - eye).dot(horizontal)
		mirror_pitch := math.atan2(-plane.position.y - height, distance)
		horizon_padding := 8 * math.pi / 180
		center_pitch := (horizon_padding + mirror_pitch) * 0.5
		look_height := height + distance * f32(math.tan(center_pitch))
		water_target := v3d.vec3(plane.position.x, look_height, plane.position.z)
		target = target.scale(1 - approach) + water_target.scale(approach)
		water_fov := f32(math.clamp((horizon_padding - mirror_pitch) * 180 / math.pi + 4, 64, 104))
		fov = mix(fov, water_fov, approach)
	}
	return v3d.look_at_with_up(v3d.vec3(eye.x, height, eye.z), target, up, v3d.Lens{
		fov: fov
		far: view_distance
	})
}

struct Orientation {
	forward v3d.Vec3
	right   v3d.Vec3
	up      v3d.Vec3
}

fn (plane &Plane) orientation() Orientation {
	forward := plane.forward()
	right := v3d.vec3(math.cosf(plane.heading), 0, math.sinf(plane.heading))
	up := right.cross(forward)
	sine, cosine := math.sinf(plane.bank), math.cosf(plane.bank)
	// A positive bank lowers the right wing around the aircraft's forward axis.
	return Orientation{forward, right.scale(cosine) - up.scale(sine), up.scale(cosine) + right.scale(sine)}
}

fn (orientation &Orientation) rotate(v v3d.Vec3) v3d.Vec3 {
	return orientation.right.scale(v.x) + orientation.up.scale(v.y) - orientation.forward.scale(v.z)
}

fn (orientation &Orientation) vertex(vertex v3d.Vertex) v3d.Vertex {
	return v3d.Vertex{
		...vertex
		position: orientation.rotate(vertex.position)
		normal:   orientation.rotate(vertex.normal)
	}
}

fn (plane &Plane) add_model(model []v3d.Object, origin ChunkCoord, mut scene v3d.Scene) {
	orientation := plane.orientation()
	position := plane.position + plane.chunk.offset(origin)
	for part in model {
		triangles := part.mesh.triangles.map(v3d.Triangle{orientation.vertex(it.a), orientation.vertex(it.b), orientation.vertex(it.c)})
		scene.objects << v3d.Object{
			...part
			mesh:      v3d.Mesh{ triangles: triangles }
			transform: v3d.Transform{ ...part.transform, position: position }
		}
	}
}

fn plane_model() []v3d.Object {
	// Local -Z points toward the nose. The broad wings make bank easy to see.
	rim := [v3d.vec3(-0.68, 0, -0.9), belly, v3d.vec3(0.68, 0, -0.9), v3d.vec3(0, 0.72, -0.9)]!
	mut fuselage := []v3d.Triangle{cap: 10}
	for i, a in rim {
		b := rim[(i + 1) % rim.len]
		fuselage << v3d.face(nose, b, a)
		fuselage << v3d.face(tail, a, b)
	}
	fuselage << v3d.face(fin_top, v3d.vec3(0, 0.12, 1.6), tail)
	fuselage << v3d.face(v3d.vec3(-1.8, 0.13, 2.38), v3d.vec3(1.8, 0.13, 2.38), tail)
	wing_front := v3d.vec3(0, 0.12, -1.4)
	wing_back := v3d.vec3(0, 0.12, 1.24)
	wings := [
		v3d.face(left_tip, left_trailing_tip, wing_back),
		v3d.face(left_tip, wing_back, wing_front),
		v3d.face(right_tip, wing_front, wing_back),
		v3d.face(right_tip, wing_back, right_trailing_tip),
		// The tapered trailing edge keeps the wings visible from the chase camera.
		v3d.face(left_trailing_tip, left_wing_bottom, wing_back),
		v3d.face(wing_back, left_wing_bottom, wing_root_bottom),
		v3d.face(wing_back, wing_root_bottom, right_trailing_tip),
		v3d.face(right_trailing_tip, wing_root_bottom, right_wing_bottom),
		v3d.face(left_tip, left_wing_bottom, left_trailing_tip),
		v3d.face(right_tip, right_trailing_tip, right_wing_bottom),
		v3d.face(left_tip, wing_root_bottom, left_wing_bottom),
		v3d.face(left_tip, wing_front, wing_root_bottom),
		v3d.face(right_tip, wing_root_bottom, wing_front),
		v3d.face(right_tip, right_wing_bottom, wing_root_bottom),
	]
	canopy_top := v3d.vec3(0, 1.08, -0.68)
	canopy_front := v3d.vec3(0, 0.52, -1.72)
	canopy_back := v3d.vec3(0, 0.36, 0.68)
	canopy_left := v3d.vec3(-0.42, 0.32, -0.5)
	canopy_right := v3d.vec3(0.42, 0.32, -0.5)
	canopy := [
		v3d.face(canopy_front, canopy_left, canopy_top),
		v3d.face(canopy_front, canopy_top, canopy_right),
		v3d.face(canopy_back, canopy_top, canopy_left),
		v3d.face(canopy_back, canopy_right, canopy_top),
	]
	return [
		v3d.Object{
			id:       1
			mesh:     v3d.Mesh{ triangles: fuselage }
			material: v3d.Material{ color: v3d.color(0.98, 0.17, 0.035) }
		},
		v3d.Object{
			id:       1
			mesh:     v3d.Mesh{ triangles: wings }
			material: v3d.Material{ color: v3d.color(0.95, 0.76, 0.36) }
		},
		v3d.Object{
			id:       1
			mesh:     v3d.Mesh{ triangles: canopy }
			material: v3d.Material{ color: v3d.color(0.047, 0.17, 0.26) }
		},
	]
}
