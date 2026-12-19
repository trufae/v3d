module v3d

import math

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

struct RayGroup {
mut:
	bounds Aabb
	count  int
}

@[inline]
fn (mut g RayGroup) include(bounds Aabb, count int) {
	if count == 0 { return }
	g.bounds = if g.count == 0 { bounds } else {
		Aabb{g.bounds.min.min(bounds.min), g.bounds.max.max(bounds.max)}
	}
	g.count += count
}

// Surface area estimates how often a ray enters a group. The common factor
// of two cancels when comparing splits.
fn (g &RayGroup) cost() f32 {
	d := g.bounds.max - g.bounds.min
	return (d.x * d.y + d.y * d.z + d.z * d.x) * g.count
}

const ray_bins = 8

// Test a few candidate planes on each axis without sorting the triangles.
// Tight groups keep long walls and floors out of unrelated shadow queries.
@[direct_array_access]
fn (mut tree RayTree) partition(start int, end int, bounds Aabb) int {
	mut best := f32(0)
	mut axis := -1
	mut pivot := f64(0)
	for k in 0 .. 3 {
		low, high := match k {
			0 { bounds.min.x, bounds.max.x }
			1 { bounds.min.y, bounds.max.y }
			else { bounds.min.z, bounds.max.z }
		}
		if high <= low { continue }
		scale := f64(ray_bins) / (f64(high) - low)
		mut bins := [ray_bins]RayGroup{}
		for i in start .. end {
			b := tree.items[i].bounds
			slot := int((f64(b.midpoint(k)) - low) * scale)
			bins[math.max(0, math.min(slot, ray_bins - 1))].include(b, 1)
		}
		mut suffix := [ray_bins + 1]RayGroup{}
		for i := ray_bins - 1; i > 0; i-- {
			suffix[i] = bins[i]
			suffix[i].include(suffix[i + 1].bounds, suffix[i + 1].count)
		}
		mut left := RayGroup{}
		for i in 1 .. ray_bins {
			left.include(bins[i - 1].bounds, bins[i - 1].count)
			if left.count == 0 || suffix[i].count == 0 { continue }
			cost := left.cost() + suffix[i].cost()
			if axis < 0 || cost < best {
				best = cost
				axis = k
				pivot = low + f64(i) / scale
			}
		}
	}
	mut mid := start
	if axis >= 0 {
		for i in start .. end {
			if tree.items[i].bounds.midpoint(axis) < pivot {
				tree.items[mid], tree.items[i] = tree.items[i], tree.items[mid]
				mid++
			}
		}
	}
	return mid
}

// Partition in place. Bound recursion for coincident or highly skewed geometry.
fn (mut tree RayTree) build(start int, end int, depth int) {
	mut bounds := tree.items[start].bounds
	for i in start + 1 .. end {
		other := tree.items[i].bounds
		bounds = Aabb{bounds.min.min(other.min), bounds.max.max(other.max)}
	}
	node := tree.nodes.len
	if end - start <= 2 {
		tree.nodes << RayNode{bounds, start, end, node + 1}
		return
	}
	tree.nodes << RayNode{bounds: bounds}
	mut mid := if depth < 32 { tree.partition(start, end, bounds) } else { start }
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
	// Both signs of zero use the same parallel slab test.
	return RayAxis{origin, if delta == 0 { math.inf(1) } else { 1.0 / f64(delta) }}
}

@[inline]
fn (axis RayAxis) clip(low f32, high f32, mut interval RayInterval) bool {
	// For a parallel ray the infinities reject origins outside the slab.
	// On a face, 0 * infinity is NaN. Ordered comparisons below then leave
	// that endpoint unchanged, including when both faces coincide.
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
