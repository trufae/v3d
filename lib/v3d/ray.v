module v3d

import math

const min_ray_distance = f32(0.0001)

struct Ray {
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
	objects   []RayMesh
	triangles []Triangle
}

struct RayMesh {
	bounds   Aabb
	start    int
	end      int
	material Material
	id       u32
}

struct RayHit {
	triangle Triangle
	material Material
	weights  Vec3
	distance f32
	id       u32
}

fn build_ray_scene(scene &Scene, options RenderOptions) RayScene {
	mut trace_geometry := options.shadows
	for obj in scene.objects {
		if obj.material.reflection.mode == .scene && obj.material.reflection.amount() > 0 {
			trace_geometry = true
			break
		}
	}
	if !trace_geometry {
		return RayScene{}
	}
	mut meshes := []RayMesh{cap: scene.objects.len}
	mut triangles := []Triangle{}
	for obj in scene.objects {
		local := obj.mesh.bounds() or { continue }
		pose := obj.transform.pose()
		bounds := pose.bounds(local)
		if !bounds.min.finite() || !bounds.max.finite() {
			continue
		}
		start := triangles.len
		for t in obj.mesh.triangles {
			triangles << pose.triangle(t)
		}
		meshes << RayMesh{bounds, start, triangles.len, options.material(obj.material), obj.id}
	}
	return RayScene{meshes, triangles}
}

fn (s &RayScene) occluded(ray Ray, limit f32) bool {
	for obj in s.objects {
		if !ray.crosses(obj.bounds, limit) { continue }
		for i in obj.start .. obj.end {
			if _, _ := ray.intersect(s.triangles[i], limit) { return true }
		}
	}
	return false
}

fn (c &RenderContext) light_blocked(light Light, point Vec3) bool {
	mut direction := light.direction
	mut distance := c.far
	if light.kind == .point {
		offset := light.position - point
		distance = offset.length()
		direction = offset.scale(1 / distance)
	}
	bias := f32(0.0004)
	return c.ray_scene.occluded(Ray{point + direction.scale(bias), direction}, distance - bias)
}

fn (s &RayScene) trace(ray Ray, max_distance f32) ?RayHit {
	mut closest := max_distance
	mut hit := ?RayHit(none)
	for obj in s.objects {
		if !ray.crosses(obj.bounds, closest) {
			continue
		}
		for i in obj.start .. obj.end {
			t := s.triangles[i]
			weights, distance := ray.intersect(t, closest) or { continue }
			closest = distance
			hit = RayHit{t, obj.material, weights, distance, obj.id}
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
