module v3d

import math

// Both experimental paths use the same subpixel grid. After clipping,
// 4096 pixels * 2^14 = 2^26. Products are bounded by 2^52 and their
// difference by 2^53, exactly representable in both i64 and f64.
const edge_scale = 1 << 14
const edge_unit = f32(1) / (edge_scale * edge_scale)

$if v3d_fixed_edges ? && v3d_step_edges ? {
	$compile_error('select one triangle edge implementation')
}

$if v3d_fixed_edges ? {
	type EdgeNumber = i64
} $else {
	type EdgeNumber = f64
}

fn snap_projection(p Projection, width int, height int) Projection {
	x := math.round(math.clamp(p.x, 0, width) * edge_scale)
	y := math.round(math.clamp(p.y, 0, height) * edge_scale)
	return Projection{f32(x / edge_scale), f32(y / edge_scale), p.depth}
}

struct EdgePoint {
	x EdgeNumber
	y EdgeNumber
}

@[inline]
fn edge_point(p Projection) EdgePoint {
	return EdgePoint{EdgeNumber(p.x * edge_scale), EdgeNumber(p.y * edge_scale)}
}

@[inline]
fn grid_edge(a EdgePoint, b EdgePoint, p EdgePoint) EdgeNumber {
	return (p.x - a.x) * (b.y - p.y) - (p.y - a.y) * (b.x - p.x)
}

struct EdgeValues {
mut:
	a EdgeNumber
	b EdgeNumber
	c EdgeNumber
}

struct EdgeSteps {
	dx    EdgeValues
	dy    EdgeValues
	scale f32
mut:
	row EdgeValues
}

// Advance before any pixel can be rejected by coverage, depth or alpha.
@[inline]
fn (mut v EdgeValues) advance(delta EdgeValues) EdgeValues {
	previous := v
	v.a += delta.a
	v.b += delta.b
	v.c += delta.c
	return previous
}

// Start at the first pixel center of this tile. Orient all three edges
// toward the inside so either winding uses the same coverage test.
fn edge_steps(pa Projection, pb Projection, pc Projection, inv_area f32, left int, top int) EdgeSteps {
	a, b, c := edge_point(pa), edge_point(pb), edge_point(pc)
	p := EdgePoint{EdgeNumber(left * edge_scale + edge_scale / 2),
		EdgeNumber(top * edge_scale + edge_scale / 2)}
	sign := if inv_area < 0 { EdgeNumber(-1) } else { EdgeNumber(1) }
	step := sign * EdgeNumber(edge_scale)
	return EdgeSteps{
		scale: math.abs(inv_area) * edge_unit
		row: EdgeValues{sign * grid_edge(b, c, p), sign * grid_edge(c, a, p), sign * grid_edge(a, b, p)}
		dx: EdgeValues{step * (c.y - b.y), step * (a.y - c.y), step * (b.y - a.y)}
		dy: EdgeValues{step * (b.x - c.x), step * (c.x - a.x), step * (a.x - b.x)}
	}
}
