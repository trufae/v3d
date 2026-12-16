module obj

import math
import os
import strconv
import v3d

// load reads one geometry mesh. Material files and object groups are ignored.
pub fn load(path string) !v3d.Mesh {
	return parse(os.read_file(path)!)
}

fn number(text string) !f32 {
	n := f32(strconv.atof64(text)!)
	if !math.is_finite(n) { return error('non-finite OBJ coordinate') }
	return n
}

fn reference(text string, count int) !int {
	value := strconv.atoi(text)!
	i := if value < 0 { count + value } else { value - 1 }
	if i < 0 || i >= count { return error('OBJ index out of range') }
	return i
}

struct Geometry {
mut:
	positions []v3d.Vec3
	normals   []v3d.Vec3
	uvs       []v3d.Vec3
	faces     []v3d.Triangle
}

fn (g &Geometry) vertex(token string) !v3d.Vertex {
	fields := token.split('/')
	if fields.len > 3 || fields[0] == '' { return error('invalid face reference') }
	p := g.positions[reference(fields[0], g.positions.len)!]
	mut uv := v3d.Vec3{}
	mut n := v3d.Vec3{}
	if fields.len > 1 && fields[1] != '' { uv = g.uvs[reference(fields[1], g.uvs.len)!] }
	if fields.len > 2 && fields[2] != '' { n = g.normals[reference(fields[2], g.normals.len)!] }
	return v3d.Vertex{ position: p, normal: n, u: uv.x, v: uv.y }
}

fn with_normal(vertex v3d.Vertex, n v3d.Vec3) v3d.Vertex {
	return if vertex.normal == (v3d.Vec3{}) { v3d.Vertex{ ...vertex, normal: n } } else { vertex }
}

fn (mut g Geometry) record(fields []string) ! {
	match fields[0] {
		'v', 'vn' {
			if fields.len < 4 { return error('expected three coordinates') }
			v := v3d.vec3(number(fields[1])!, number(fields[2])!, number(fields[3])!)
			if fields[0] == 'v' { g.positions << v } else { g.normals << v.normalized() }
		}
		'vt' {
			if fields.len < 3 { return error('expected two texture coordinates') }
			g.uvs << v3d.vec3(number(fields[1])!, 1 - number(fields[2])!, 0)
		}
		'f' {
			if fields.len < 4 { return error('expected at least three face vertices') }
			a := g.vertex(fields[1])!
			mut b := g.vertex(fields[2])!
			for i in 3 .. fields.len {
				c := g.vertex(fields[i])!
				n := (b.position - a.position).cross(c.position - a.position).normalized()
				g.faces << v3d.Triangle{ a: with_normal(a, n), b: with_normal(b, n), c: with_normal(c, n) }
				b = c
			}
		}
		else {}
	}
}

// parse triangulates convex polygons and resolves negative indices at each face.
pub fn parse(text string) !v3d.Mesh {
	mut g := Geometry{}
	for i, line in text.split_into_lines() {
		fields := line.all_before('#').fields()
		if fields.len == 0 { continue }
		g.record(fields) or { return error('OBJ line ${i + 1}: ${err.msg()}') }
	}
	if g.faces.len == 0 { return error('no OBJ faces') }
	return v3d.Mesh{ triangles: g.faces }
}
