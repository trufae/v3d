module main

import math
import os
import strconv
import v3d

fn write_obj(path string, project &Project) ! {
	if !project.entities.any(it.kind.is_mesh() && it.mesh().triangles.len > 0) {
		return error('Select a mesh to export as Wavefront OBJ')
	}
	save_atomic_with(path, fn [project] (mut file os.File) ! {
		file.writeln('# VTK Tender Wavefront geometry')!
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
			r.triangles << v3d.triangulate(corners)!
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
