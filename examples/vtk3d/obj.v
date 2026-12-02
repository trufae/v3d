module main

import math
import os
import strconv
import v3d
import vtk

fn write_obj(path string, project &Project) ! {
	if !project.entities.any(it.kind.is_mesh() && it.mesh().triangles.len > 0) {
		return error('Select a mesh to export as Wavefront OBJ')
	}
	vtk.save_atomic_with(path, fn [project] (mut file os.File) ! {
		file.writeln('# VTK3D Wavefront geometry')!
		mut index := 1
		for item in project.entities {
			if !item.kind.is_mesh() { continue }
			file.writeln('o ${item.name.replace('#', '_')}')!
			for t in project.world_mesh(item).triangles {
				for vertex in triangle_corners(t) {
					p, n := vertex.position, vertex.normal
					file.writeln('v ${p.x} ${p.y} ${p.z}')!
					file.writeln('vt ${vertex.u} ${1 - vertex.v}')!
					file.writeln('vn ${n.x} ${n.y} ${n.z}')!
				}
				b, c := index + 1, index + 2
				file.writeln('f ${index}/${index}/${index} ${b}/${b}/${b} ${c}/${c}/${c}')!
				index += 3
			}
		}
	})!
}

struct ObjReader {
mut:
	positions []v3d.Vec3
	normals   []v3d.Vec3
	uvs       []v3d.Vec3
	triangles []v3d.Triangle
}

fn read_obj(document string) !v3d.Mesh {
	mut reader := ObjReader{}
	for line, text in document.split_into_lines() {
		parts := text.all_before('#').fields()
		if parts.len == 0 { continue }
		reader.read_line(parts) or { return error('OBJ line ${line + 1}: ${err.msg()}') }
	}
	if reader.triangles.len == 0 { return error('OBJ has no polygon faces') }
	return v3d.Mesh{ triangles: reader.triangles }
}

fn obj_number(text string) !f32 {
	x := f32(strconv.atof64(text)!)
	if !math.is_finite(x) { return error('Expected a finite coordinate') }
	return x
}

fn (mut r ObjReader) read_line(parts []string) ! {
	match parts[0] {
		'v', 'vn' {
			if parts.len < 4 { return error('Expected three coordinates') }
			v := v3d.vec3(obj_number(parts[1])!, obj_number(parts[2])!, obj_number(parts[3])!)
			if parts[0] == 'v' { r.positions << v } else { r.normals << v.normalized() }
		}
		'vt' {
			if parts.len < 2 { return error('Expected a texture coordinate') }
			v := if parts.len >= 3 { obj_number(parts[2])! } else { f32(0) }
			r.uvs << v3d.vec3(obj_number(parts[1])!, 1 - v, 0)
		}
		'f' {
			mut corners := []v3d.Vertex{cap: parts.len - 1}
			for token in parts[1..] { corners << r.corner(token)! }
			r.triangles << triangulate_obj(corners)!
		}
		else {}
	}
}

fn obj_index(text string, len int) !int {
	number := int(strconv.parse_int(text, 10, 32)!)
	index := if number < 0 { len + number } else { number - 1 }
	if index < 0 || index >= len { return error('Index ${text} is outside the available elements') }
	return index
}

fn (r &ObjReader) corner(token string) !v3d.Vertex {
	indices := token.split('/')
	if indices.len > 3 { return error('Invalid face index ${token}') }
	position := r.positions[obj_index(indices[0], r.positions.len)!]
	uv := if indices.len > 1 && indices[1] != '' {
		r.uvs[obj_index(indices[1], r.uvs.len)!]
	} else {
		v3d.Vec3{}
	}
	normal := if indices.len > 2 && indices[2] != '' {
		r.normals[obj_index(indices[2], r.normals.len)!]
	} else {
		v3d.Vec3{}
	}
	return v3d.Vertex{position, normal, uv.x, uv.y}
}

fn triangulate_obj(vertices []v3d.Vertex) ![]v3d.Triangle {
	if vertices.len < 3 { return error('A face needs at least three vertices') }
	origin := vertices[0].position
	mut area := v3d.Vec3{}
	for i in 1 .. vertices.len - 1 {
		area = area + (vertices[i].position - origin).cross(vertices[i + 1].position - origin)
	}
	normal := area.normalized()
	if normal == v3d.Vec3{} { return error('A face has zero area') }
	mut polygon := vertices.map(v3d.Vertex{it.position, if it.normal == v3d.Vec3{} {
		normal
	} else {
		it.normal
	}, it.u, it.v})
	mut result := []v3d.Triangle{cap: vertices.len - 2}
	// Remove convex ears containing no other corner in the face plane.
	for polygon.len > 3 {
		mut found := false
		for i, b in polygon {
			previous, next := (i + polygon.len - 1) % polygon.len, (i + 1) % polygon.len
			a, c := polygon[previous], polygon[next]
			if orientation(a.position, b.position, c.position, normal) <= 0 { continue }
			mut contains := false
			for j, vertex in polygon {
				if j == i || j == previous || j == next { continue }
				p := vertex.position
				if orientation(a.position, b.position, p, normal) >= 0
					&& orientation(b.position, c.position, p, normal) >= 0
					&& orientation(c.position, a.position, p, normal) >= 0 {
					contains = true
					break
				}
			}
			if !contains {
				result << v3d.Triangle{a, b, c}
				polygon.delete(i)
				found = true
				break
			}
		}
		if !found { return error('Cannot triangulate face with overlapping or invalid edges') }
	}
	result << v3d.Triangle{polygon[0], polygon[1], polygon[2]}
	return result
}

fn orientation(a v3d.Vec3, b v3d.Vec3, c v3d.Vec3, normal v3d.Vec3) f32 {
	return (b - a).cross(c - a).dot(normal)
}
