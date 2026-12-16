module v3d

import math

// Use exact coordinates, including across UV seams. Treat both zeros alike.
fn normal_key(p Vec3) string {
	return '${math.f32_bits(p.x + 0)}:${math.f32_bits(p.y + 0)}:${math.f32_bits(p.z + 0)}'
}

fn (t Triangle) area_normal() Vec3 {
	return (t.b.position - t.a.position).cross(t.c.position - t.a.position)
}

// with_normals generates flat or area-weighted smooth normals.
pub fn (m &Mesh) with_normals(smooth bool) Mesh {
	mut sums := map[string]Vec3{}
	if smooth {
		for i in 0 .. m.triangle_count() {
			t := m.triangle(i)
			n := t.area_normal()
			for v in [t.a, t.b, t.c]! {
				k := normal_key(v.position)
				sums[k] = sums[k] + n
			}
		}
	}
	mut triangles := []Triangle{cap: m.triangle_count()}
	for i in 0 .. m.triangle_count() {
		t := m.triangle(i)
		n := t.area_normal().normalized()
		mut vs := [t.a, t.b, t.c]!
		for j, v in vs {
			vs[j] = Vertex{ ...v, normal: if smooth {
				sums[normal_key(v.position)].normalized()
			} else {
				n
			} }
		}
		triangles << Triangle{vs[0], vs[1], vs[2]}
	}
	return Mesh{ triangles: triangles }
}

fn flipped(v Vertex) Vertex {
	return Vertex{ ...v, normal: v.normal.scale(-1) }
}

pub fn (m &Mesh) reversed_winding() Mesh {
	mut triangles := []Triangle{cap: m.triangle_count()}
	for i in 0 .. m.triangle_count() {
		t := m.triangle(i)
		triangles << Triangle{flipped(t.a), flipped(t.c), flipped(t.b)}
	}
	return Mesh{ triangles: triangles }
}

pub fn merge_meshes(meshes []Mesh) Mesh {
	mut triangles := []Triangle{}
	for m in meshes {
		for i in 0 .. m.triangle_count() { triangles << m.triangle(i) }
	}
	return Mesh{ triangles: triangles }
}
