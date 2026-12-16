module v3d

import math

const min_ray_distance = f32(0.0001)

pub struct Ray {
pub:
	origin    Vec3
	direction Vec3
}

struct RaySlab {
	min   f32
	max   f32
	start f32
	delta f32
}

struct RayScene {
mut:
	objects      []RayMesh
	triangles    []Triangle
	blockers     []ShadowTriangle
	shadow_tree  []ShadowNode
	shadow_roots [][2]int
}

struct RayMesh {
	bounds      Aabb
	start       int
	end         int
	material    Material
	id          u32
	shadow_only bool
}

fn (m &RayMesh) cutout(t Triangle, weights Vec3) bool {
	if m.material.alpha_test <= 0 {
		return false
	}
	u := t.a.u * weights.x + t.b.u * weights.y + t.c.u * weights.z
	v := t.a.v * weights.x + t.b.v * weights.y + t.c.v * weights.z
	return m.material.cutout_at(u, v)
}

struct RayHit {
	triangle Triangle
	material Material
	weights  Vec3
	distance f32
	id       u32
	index    int
}

fn build_ray_scene(scene &Scene, options RenderOptions, query bool) RayScene {
	mut trace_geometry := query || options.shadows
	for obj in scene.objects {
		if obj.material.reflection.mode == .scene && obj.material.reflection.amount() > 0 {
			trace_geometry = true
			break
		}
	}
	if !trace_geometry {
		return RayScene{}
	}
	mut rays := RayScene{
		objects: []RayMesh{cap: scene.objects.len + scene.shadow_objects.len}
	}
	for obj in scene.objects {
		rays.add_object(&obj, options, false)
	}
	if options.shadows {
		for obj in scene.shadow_objects {
			rays.add_object(&obj, options, true)
		}
	}
	return rays
}

fn (mut s RayScene) add_object(obj &Object, options RenderOptions, shadow_only bool) {
	local := obj.mesh.bounds() or { return }
	pose := obj.transform.pose()
	bounds := pose.bounds(local)
	if !bounds.min.finite() || !bounds.max.finite() {
		return
	}
	start := s.triangles.len
	for i in 0 .. obj.mesh.triangle_count() {
		s.triangles << pose.triangle(obj.mesh.triangle(i))
	}
	s.objects << RayMesh{bounds, start, s.triangles.len, options.material(obj.material), obj.id, shadow_only}
}

fn (c &RenderContext) light_blocked(index int, light Light, point Vec3) bool {
	mut direction := light.direction
	mut distance := c.far
	if light.kind == .point {
		offset := light.position - point
		distance = offset.length()
		direction = offset.scale(1 / distance)
	}
	bias := f32(0.0004)
	return c.ray_scene.occluded(index, Ray{point + direction.scale(bias), direction}, distance - bias)
}

fn (s &RayScene) trace(ray Ray, max_distance f32) ?RayHit {
	mut closest := max_distance
	mut hit := ?RayHit(none)
	for obj in s.objects {
		if obj.shadow_only || !ray.crosses(obj.bounds, closest) {
			continue
		}
		for i in obj.start .. obj.end {
			t := s.triangles[i]
			weights, distance := ray.intersect(t, closest) or { continue }
			if obj.cutout(t, weights) {
				continue
			}
			closest = distance
			hit = RayHit{t, obj.material, weights, distance, obj.id, i - obj.start}
		}
	}
	return hit
}

fn (r Ray) crosses(bounds Aabb, limit f32) bool {
	mut near, mut far := min_ray_distance, limit
	for axis in [RaySlab{bounds.min.x, bounds.max.x, r.origin.x, r.direction.x},
		RaySlab{bounds.min.y, bounds.max.y, r.origin.y, r.direction.y},
		RaySlab{bounds.min.z, bounds.max.z, r.origin.z, r.direction.z}]! {
		if axis.delta == 0 {
			if axis.start < axis.min || axis.start > axis.max {
				return false
			}
			continue
		}
		a, b := (axis.min - axis.start) / axis.delta, (axis.max - axis.start) / axis.delta
		near = math.max(near, math.min(a, b))
		far = math.min(far, math.max(a, b))
		if near > far {
			return false
		}
	}
	return true
}

fn (r Ray) intersect(t Triangle, limit f32) ?(Vec3, f32) {
	ab, ac := t.b.position - t.a.position, t.c.position - t.a.position
	p := r.direction.cross(ac)
	det := ab.dot(p)
	if det == 0 || !math.is_finite(det) {
		return none
	}
	offset := r.origin - t.a.position
	u := offset.dot(p) / det
	if u < 0 || u > 1 {
		return none
	}
	q := offset.cross(ab)
	v := r.direction.dot(q) / det
	if v < 0 || u + v > 1 {
		return none
	}
	distance := ac.dot(q) / det
	if distance > min_ray_distance && distance < limit {
		return vec3(1 - u - v, u, v), distance
	}
	return none
}

pub struct RaycastHit {
pub:
	object_id u32
	triangle_index u32
	distance f32
	position Vec3
	normal Vec3
	u f32
	v f32
}

// raycast queries visible geometry, including off-screen meshes, in world units.
// Alpha cutouts are skipped. The range is exclusive at both ends.
pub fn (s &Scene) raycast(ray Ray, max_distance f32) ?RaycastHit {
	dir := ray.direction.normalized()
	if !ray.origin.finite() || dir == (Vec3{}) || !math.is_finite(max_distance)
		|| max_distance <= min_ray_distance { return none }
	rays := build_ray_scene(s, RenderOptions{}, true)
	hit := rays.trace(Ray{ray.origin, dir}, max_distance) or { return none }
	t := hit.triangle
	f := fragment_at(t.a, t.b, t.c, hit.weights, hit.distance, hit.id)
	return RaycastHit{hit.id, u32(hit.index), hit.distance, f.position, f.normal, f.u, f.v}
}
