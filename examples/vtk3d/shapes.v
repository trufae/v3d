module main

import math
import v3d

const torus_mesh = make_torus(32, 12)
const plane_mesh = make_plane()

fn quad(a v3d.Vec3, b v3d.Vec3, c v3d.Vec3, d v3d.Vec3) [2]v3d.Triangle {
	n := (b - a).cross(c - a).normalized()
	va, vb := v3d.Vertex{a, n, 0, 0}, v3d.Vertex{b, n, 1, 0}
	vc, vd := v3d.Vertex{c, n, 1, 1}, v3d.Vertex{d, n, 0, 1}
	return [v3d.Triangle{va, vb, vc}, v3d.Triangle{va, vc, vd}]!
}

fn make_plane() v3d.Mesh {
	p := quad(v3d.vec3(-1, 0, -1), v3d.vec3(-1, 0, 1), v3d.vec3(1, 0, 1), v3d.vec3(1, 0, -1))
	return v3d.Mesh{ triangles: [p[0], p[1]] }
}

fn polygon_mesh(sides int, pyramid bool) v3d.Mesh {
	mut triangles := []v3d.Triangle{cap: sides * 4}
	bottom, top := v3d.vec3(0, -1, 0), v3d.vec3(0, 1, 0)
	for i in 0 .. sides {
		a := f32(2 * math.pi) * i / sides
		b := f32(2 * math.pi) * ((i + 1) % sides) / sides
		at, bt := v3d.vec3(math.cosf(a), 1, math.sinf(a)), v3d.vec3(math.cosf(b), 1, math.sinf(b))
		ab, bb := at - v3d.vec3(0, 2, 0), bt - v3d.vec3(0, 2, 0)
		triangles << v3d.face(bottom, ab, bb)
		if pyramid {
			triangles << v3d.face(ab, top, bb)
		} else {
			triangles << v3d.face(top, bt, at)
			side := quad(ab, at, bt, bb)
			triangles << side[0]
			triangles << side[1]
		}
	}
	return v3d.Mesh{ triangles: triangles }
}

fn make_torus(columns int, rows int) v3d.Mesh {
	stride := columns + 1
	mut verts := []v3d.Vertex{cap: stride * (rows + 1)}
	for y in 0 .. rows + 1 {
		v := f32(y) / rows
		latitude := f32(y % rows) / rows * f32(2 * math.pi)
		for x in 0 .. columns + 1 {
			u := f32(x) / columns
			angle := f32(x % columns) / columns * f32(2 * math.pi)
			radial := v3d.vec3(math.cosf(angle), 0, math.sinf(angle))
			normal := radial.scale(math.cosf(latitude)) + v3d.vec3(0, math.sinf(latitude), 0)
			verts << v3d.Vertex{radial.scale(0.82) + normal.scale(0.32), normal, u, v}
		}
	}
	mut triangles := []v3d.Triangle{cap: 2 * columns * rows}
	for y in 0 .. rows {
		for x in 0 .. columns {
			i := y * stride + x
			a, b := verts[i], verts[i + 1]
			c, d := verts[i + stride + 1], verts[i + stride]
			triangles << v3d.Triangle{a, d, c}
			triangles << v3d.Triangle{a, c, b}
		}
	}
	return v3d.Mesh{ triangles: triangles }
}

fn make_sphere(columns int, rows int) v3d.Mesh {
	stride := columns + 1
	mut vertices := []v3d.Vertex{cap: stride * (rows + 1)}
	for y in 0 .. rows + 1 {
		v := f32(y) / rows
		latitude := v * f32(math.pi)
		ring := if y == 0 || y == rows { f32(0) } else { math.sinf(latitude) }
		for x in 0 .. columns + 1 {
			u := f32(x) / columns
			longitude := f32(x % columns) / columns * f32(2 * math.pi)
			normal := v3d.vec3(ring * math.cosf(longitude), math.cosf(latitude), ring * math.sinf(longitude))
			vertices << v3d.Vertex{normal, normal, u, v}
		}
	}
	mut triangles := []v3d.Triangle{cap: 2 * columns * (rows - 1)}
	for y in 0 .. rows {
		for x in 0 .. columns {
			i := y * stride + x
			a, b := vertices[i], vertices[i + 1]
			c, d := vertices[i + stride + 1], vertices[i + stride]
			if y > 0 {
				triangles << v3d.Triangle{a, b, c}
			}
			if y < rows - 1 {
				triangles << v3d.Triangle{a, c, d}
			}
		}
	}
	return v3d.Mesh{ triangles: triangles }
}
