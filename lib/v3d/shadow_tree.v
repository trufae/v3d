module v3d

fn (mut s RayScene) prepare_shadows(lights []Light) {
	s.shadows.items.clear()
	s.shadows.nodes.clear()
	s.shadow_roots.clear()
	// All active directional lights can reach the same geometry.
	mut directional := -1
	for light in lights {
		if light.kind == .directional && light.intensity > 0 {
			if directional >= 0 {
				root := s.shadow_roots[directional]
				s.shadow_roots << root
				continue
			}
			directional = s.shadow_roots.len
		}
		start := s.shadows.items.len
		root := s.shadows.nodes.len
		for i, obj in s.objects {
			if obj.material.no_shadow || !light.reaches(obj.bounds) { continue }
			for j, t in obj.triangles {
				bounds := triangle_bounds(&t)
				if light.reaches(bounds) {
					s.shadows.items << RayItem{bounds, j, i}
				}
			}
		}
		if s.shadows.items.len > start {
			s.shadows.build(start, s.shadows.items.len, 0)
		}
		s.shadow_roots << [root, s.shadows.nodes.len]!
	}
}

// Only the private builder supplies node and triangle indices.
@[direct_array_access]
fn (s &RayScene) occluded(light int, ray Ray, limit f32) bool {
	range := s.shadow_roots[light]
	if range[0] == range[1] || limit <= min_ray_distance { return false }
	segment := ray.segment()
	mut i := range[0]
	for i < range[1] {
		node := &s.shadows.nodes[i]
		if !segment.crosses(node.bounds, limit) {
			i = node.next
			continue
		}
		for j in node.start .. node.end {
			blocker := &s.shadows.items[j]
			obj := &s.objects[blocker.object]
			t := &obj.triangles[blocker.triangle]
			weights, _ := ray.intersect(t, limit) or { continue }
			if !obj.cutout(t, weights) { return true }
		}
		i++
	}
	return false
}

// Color, rotation and positive intensity changes do not affect blocker membership.
fn same_light_ranges(a []Light, b []Light) bool {
	if a.len != b.len { return false }
	for i, light in a {
		other := b[i]
		if light.kind != other.kind || (light.intensity > 0) != (other.intensity > 0) {
			return false
		}
		if light.kind != .directional && (light.position != other.position || light.range != other.range) {
			return false
		}
	}
	return true
}
