module v3d

import math

// Each row in the profile revolves about Y. Repeated rows can have
// different normals and UVs at a sharp edge.
struct Ring {
	radius f32
	y f32
	nr f32
	ny f32
}

fn positive_size(n f32) bool {
	return math.is_finite(n) && n > 0
}

fn check_grid(columns int, rows int) ! {
	if columns < 1 || rows < 1 || columns > max_subdivisions || rows > max_subdivisions
		|| columns * rows > max_grid_cells {
		return error('invalid subdivision count')
	}
}

fn connect(mut indices []u32, i u32, stride u32, bottom bool, top bool) {
	if bottom { indices << [i, i + 1, i + stride] }
	if top { indices << [i + 1, i + stride + 1, i + stride] }
}

fn revolve(profile []Ring, segments int) !Mesh {
	if segments < 3 { return error('expected at least three radial segments') }
	check_grid(segments, profile.len - 1)!
	mut vertices := []Vertex{cap: profile.len * (segments + 1)}
	mut indices := []u32{cap: 6 * (profile.len - 1) * segments}
	for j, row in profile {
		for i in 0 .. segments + 1 {
			angle := f32(2 * math.pi * (i % segments) / segments)
			x, z := math.cosf(angle), -math.sinf(angle)
			p := vec3(row.radius * x, row.y, row.radius * z)
			n := vec3(row.nr * x, row.ny, row.nr * z)
			vertices << Vertex{p, n, f32(i) / segments, 1 - f32(j) / (profile.len - 1)}
			if i == segments || j == profile.len - 1 { continue }
			next := profile[j + 1]
			if row.radius == next.radius && row.y == next.y { continue }
			connect(mut indices, u32(vertices.len - 1), u32(segments + 1), row.radius > 0, next.radius > 0)
		}
	}
	return Mesh{vertices: vertices, indices: indices}
}

fn arc(radius f32, angle f32, y f32) Ring {
	x, h := math.cosf(angle), math.sinf(angle)
	return Ring{radius * x, y + radius * h, x, h}
}

pub fn sphere(radius f32, segments int, stacks int) !Mesh {
	if !positive_size(radius) || stacks < 2 { return error('invalid sphere') }
	check_grid(segments, stacks)!
	mut rows := [Ring{0, -radius, 0, -1}]
	for j in 1 .. stacks {
		rows << arc(radius, f32(math.pi * (f64(j) / stacks - 0.5)), 0)
	}
	rows << Ring{0, radius, 0, 1}
	return revolve(rows, segments)
}

// height is the straight section between the hemisphere centers.
pub fn capsule(radius f32, height f32, segments int, rings int) !Mesh {
	if !positive_size(radius) || !positive_size(height) || rings < 1 || rings > max_capsule_rings {
		return error('invalid capsule')
	}
	h := height * 0.5
	mut rows := [Ring{0, -h - radius, 0, -1}]
	for j in 1 .. rings + 1 {
		rows << arc(radius, f32(math.pi * 0.5 * (f64(j) / rings - 1)), -h)
	}
	for j in 0 .. rings {
		rows << arc(radius, f32(math.pi * 0.5 * j / rings), h)
	}
	rows << Ring{0, h + radius, 0, 1}
	return revolve(rows, segments)
}

pub fn cylinder(radius f32, height f32, segments int) !Mesh {
	if !positive_size(radius) || !positive_size(height) { return error('invalid cylinder') }
	h := height * 0.5
	return revolve([Ring{0, -h, 0, -1}, Ring{radius, -h, 0, -1}, Ring{radius, -h, 1, 0},
		Ring{radius, h, 1, 0}, Ring{radius, h, 0, 1}, Ring{0, h, 0, 1}], segments)
}

pub fn cone(radius f32, height f32, segments int) !Mesh {
	if !positive_size(radius) || !positive_size(height) { return error('invalid cone') }
	h := height * 0.5
	n := vec3(height, radius, 0).normalized()
	return revolve([Ring{0, -h, 0, -1}, Ring{radius, -h, 0, -1},
		Ring{radius, -h, n.x, n.y}, Ring{0, h, n.x, n.y}], segments)
}

pub fn torus(major f32, minor f32, segments int, sides int) !Mesh {
	if !positive_size(major) || !positive_size(minor) || major <= minor || sides < 3 {
		return error('invalid torus')
	}
	check_grid(segments, sides)!
	mut rows := []Ring{cap: sides + 1}
	for i in 0 .. sides + 1 {
		r := arc(minor, f32(2 * math.pi * (i % sides) / sides), 0)
		rows << Ring{major + r.radius, r.y, r.nr, r.ny}
	}
	return revolve(rows, segments)
}

pub fn plane(width f32, depth f32) !Mesh {
	return grid(width, depth, 1, 1)
}

// grid builds a centered XZ plane with one UV tile and upward normals.
pub fn grid(width f32, depth f32, columns int, rows int) !Mesh {
	if !positive_size(width) || !positive_size(depth) { return error('invalid grid size') }
	check_grid(columns, rows)!
	mut vertices := []Vertex{cap: (columns + 1) * (rows + 1)}
	mut indices := []u32{cap: columns * rows * 6}
	for j in 0 .. rows + 1 {
		for i in 0 .. columns + 1 {
			u, v := f32(i) / columns, f32(j) / rows
			p := vec3((u - 0.5) * width, 0, (0.5 - v) * depth)
			vertices << Vertex{p, vec3(0, 1, 0), u, v}
			if i < columns && j < rows {
				connect(mut indices, u32(vertices.len - 1), u32(columns + 1), true, true)
			}
		}
	}
	return Mesh{vertices: vertices, indices: indices}
}
