module v3d

struct RayItem {
	bounds   Aabb
	triangle int
	object   int
}

struct RayNode {
	bounds Aabb
	start  int
	end    int
mut:
	// Nodes are in preorder. A miss skips the entire subtree.
	next int
}

struct RayTree {
mut:
	items []RayItem
	nodes []RayNode
}

fn triangle_bounds(t &Triangle) Aabb {
	a, b, c := t.a.position, t.b.position, t.c.position
	return Aabb{a.min(b).min(c), a.max(b).max(c)}
}

fn (b Aabb) midpoint(axis int) f32 {
	return match axis {
		0 { b.min.x * 0.5 + b.max.x * 0.5 }
		1 { b.min.y * 0.5 + b.max.y * 0.5 }
		else { b.min.z * 0.5 + b.max.z * 0.5 }
	}
}

// Partition in place. Bound recursion for coincident or highly skewed geometry.
fn (mut tree RayTree) build(start int, end int, depth int) {
	mut bounds := tree.items[start].bounds
	for i in start + 1 .. end {
		other := tree.items[i].bounds
		bounds = Aabb{bounds.min.min(other.min), bounds.max.max(other.max)}
	}
	node := tree.nodes.len
	if end - start <= 4 {
		tree.nodes << RayNode{bounds, start, end, node + 1}
		return
	}
	tree.nodes << RayNode{bounds: bounds}
	span := bounds.max - bounds.min
	axis := if span.x >= span.y && span.x >= span.z { 0 } else if span.y >= span.z { 1 } else { 2 }
	pivot := bounds.midpoint(axis)
	mut mid := start
	if depth < 32 {
		for i in start .. end {
			if tree.items[i].bounds.midpoint(axis) < pivot {
				tree.items[mid], tree.items[i] = tree.items[i], tree.items[mid]
				mid++
			}
		}
	}
	if mid == start || mid == end { mid = start + (end - start) / 2 }
	tree.build(start, mid, depth + 1)
	tree.build(mid, end, depth + 1)
	tree.nodes[node].next = tree.nodes.len
}

struct RaySegment {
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

fn (r Ray) segment() RaySegment {
	return RaySegment{ray_axis(r.origin.x, r.direction.x), ray_axis(r.origin.y, r.direction.y),
		ray_axis(r.origin.z, r.direction.z)}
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
	enter, leave := if axis.inverse > 0 { a, b } else { b, a }
	if enter > interval.near { interval.near = enter }
	if leave < interval.far { interval.far = leave }
	return interval.near <= interval.far
}

@[inline]
fn (s &RaySegment) crosses(bounds Aabb, limit f32) bool {
	mut interval := RayInterval{min_ray_distance, limit}
	return s.x.clip(bounds.min.x, bounds.max.x, mut interval)
		&& s.y.clip(bounds.min.y, bounds.max.y, mut interval)
		&& s.z.clip(bounds.min.z, bounds.max.z, mut interval)
}
