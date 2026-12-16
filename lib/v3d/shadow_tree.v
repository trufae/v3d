module v3d

import math

struct ShadowTriangle {
	bounds   Aabb
	triangle int
	object   int
}

struct ShadowNode {
	bounds Aabb
	start  int
	end    int
mut:
	// next skips this node and all its descendants.
	next int
}

fn (mut s RayScene) prepare_shadows(lights []Light) {
	s.blockers.clear()
	s.shadow_tree.clear()
	s.shadow_roots.clear()
	mut bounds := [][]Aabb{cap: s.objects.len}
	for obj in s.objects {
		mut boxes := []Aabb{cap: obj.triangles.len}
		for t in obj.triangles {
			a, b, c := t.a.position, t.b.position, t.c.position
			boxes << Aabb{a.min(b).min(c), a.max(b).max(c)}
		}
		bounds << boxes
	}
	for light in lights {
		start := s.blockers.len
		root := s.shadow_tree.len
		for i, obj in s.objects {
			if obj.material.no_shadow || !light.reaches(obj.bounds) {
				continue
			}
			for j, box in bounds[i] {
				if light.reaches(box) {
					s.blockers << ShadowTriangle{box, j, i}
				}
			}
		}
		if s.blockers.len > start {
			s.build_shadow_node(start, s.blockers.len)
		}
		s.shadow_roots << [root, s.shadow_tree.len]!
	}
}

fn (mut s RayScene) build_shadow_node(start int, end int) {
	mut bounds := s.blockers[start].bounds
	for i in start + 1 .. end {
		other := s.blockers[i].bounds
		bounds = Aabb{bounds.min.min(other.min), bounds.max.max(other.max)}
	}
	if end - start <= 4 {
		s.shadow_tree << ShadowNode{bounds, start, end, s.shadow_tree.len + 1}
		return
	}
	node := s.shadow_tree.len
	s.shadow_tree << ShadowNode{ bounds: bounds }
	span := bounds.max - bounds.min
	axis := if span.x >= span.y && span.x >= span.z {
		0
	} else if span.y >= span.z {
		1
	} else {
		2
	}
	mut triangles := unsafe { s.blockers[start..end] }
	triangles.sort_with_compare(fn [axis] (a &ShadowTriangle, b &ShadowTriangle) int {
		center_a := a.bounds.min + a.bounds.max
		center_b := b.bounds.min + b.bounds.max
		delta := center_a - center_b
		difference := match axis {
			0 { delta.x }
			1 { delta.y }
			else { delta.z }
		}
		return if difference < 0 {
			-1
		} else if difference > 0 {
			1
		} else {
			0
		}
	})
	mid := start + (end - start) / 2
	s.build_shadow_node(start, mid)
	s.build_shadow_node(mid, end)
	s.shadow_tree[node].next = s.shadow_tree.len
}

struct ShadowSegment {
	x RayAxis
	y RayAxis
	z RayAxis
}

struct RayAxis {
	origin  f64
	inverse f64
}

struct RayInterval {
mut:
	near f64
	far  f64
}

fn ray_axis(origin f32, delta f32) RayAxis {
	return RayAxis{origin, if delta == 0 { 0.0 } else { 1.0 / f64(delta) }}
}

@[inline]
fn (axis RayAxis) clip(low f32, high f32, mut interval RayInterval) bool {
	if axis.inverse == 0 {
		return axis.origin >= low && axis.origin <= high
	}
	a, b := (low - axis.origin) * axis.inverse, (high - axis.origin) * axis.inverse
	interval.near = math.max(interval.near, math.min(a, b))
	interval.far = math.min(interval.far, math.max(a, b))
	return interval.near <= interval.far
}

@[inline]
fn (s &ShadowSegment) crosses(bounds Aabb, limit f32) bool {
	mut interval := RayInterval{min_ray_distance, limit}
	return s.x.clip(bounds.min.x, bounds.max.x, mut interval)
		&& s.y.clip(bounds.min.y, bounds.max.y, mut interval)
		&& s.z.clip(bounds.min.z, bounds.max.z, mut interval)
}

fn (s &RayScene) occluded(light int, ray Ray, limit f32) bool {
	range := s.shadow_roots[light]
	if range[0] == range[1] || limit <= min_ray_distance {
		return false
	}
	segment := ShadowSegment{
		x: ray_axis(ray.origin.x, ray.direction.x)
		y: ray_axis(ray.origin.y, ray.direction.y)
		z: ray_axis(ray.origin.z, ray.direction.z)
	}
	mut i := range[0]
	for i < range[1] {
		node := &s.shadow_tree[i]
		if !segment.crosses(node.bounds, limit) {
			i = node.next
			continue
		}
		for j in node.start .. node.end {
			blocker := &s.blockers[j]
			t := s.objects[blocker.object].triangles[blocker.triangle]
			weights, _ := ray.intersect(t, limit) or { continue }
			if !s.objects[blocker.object].cutout(t, weights) {
				return true
			}
		}
		i++
	}
	return false
}
