module v3d

pub struct Vertex {
pub:
	position Vec3
	normal   Vec3
	u        f32
	v        f32
}

pub struct Triangle {
pub:
	a Vertex
	b Vertex
	c Vertex
}

// face creates a flat-shaded triangle with UVs (0,0), (1,0), (0,1).
pub fn face(a Vec3, b Vec3, c Vec3) Triangle {
	normal := (b - a).cross(c - a).normalized()
	return Triangle{Vertex{a, normal, 0, 0}, Vertex{b, normal, 1, 0}, Vertex{c, normal, 0, 1}}
}

pub struct Mesh {
pub:
	triangles []Triangle
}

// box returns a centered mesh with one full UV tile per face.
pub fn box(size Vec3) Mesh {
	h := size.abs().scale(0.5)
	p := [vec3(-h.x, -h.y, -h.z), vec3(h.x, -h.y, -h.z), vec3(h.x, h.y, -h.z), vec3(-h.x, h.y, -h.z),
		vec3(-h.x, -h.y, h.z), vec3(h.x, -h.y, h.z), vec3(h.x, h.y, h.z), vec3(-h.x, h.y, h.z)]!
	faces := [[1, 0, 3, 2]!, [4, 5, 6, 7]!, [0, 4, 7, 3]!, [5, 1, 2, 6]!, [7, 6, 2, 3]!, [0, 1,
		5, 4]!]!
	mut triangles := []Triangle{cap: 12}
	for corners in faces {
		a, b, c, d := p[corners[0]], p[corners[1]], p[corners[2]], p[corners[3]]
		n := (b - a).cross(d - a).normalized()
		va, vb, vc, vd := Vertex{a, n, 0, 0}, Vertex{b, n, 1, 0}, Vertex{c, n, 1, 1}, Vertex{d, n, 0, 1}
		triangles << Triangle{va, vb, vc}
		triangles << Triangle{va, vc, vd}
	}
	return Mesh{ triangles: triangles }
}

// bounds gives the mesh's local-space bounds. Empty or non-finite meshes have no bounds.
pub fn (m &Mesh) bounds() ?Aabb {
	if m.triangles.len == 0 {
		return none
	}
	mut low := m.triangles[0].a.position
	mut high := low
	for t in m.triangles {
		for v in [t.a, t.b, t.c]! {
			if !v.position.finite() {
				return none
			}
			low = low.min(v.position)
			high = high.max(v.position)
		}
	}
	return Aabb{low, high}
}

// quad maps one UV tile onto four corners in top-left, top-right,
// bottom-right, bottom-left order. Winding determines the face normal.
pub fn quad(a Vec3, b Vec3, c Vec3, d Vec3) [2]Triangle {
	n := (b - a).cross(d - a).normalized()
	va, vb := Vertex{a, n, 0, 0}, Vertex{b, n, 1, 0}
	vc, vd := Vertex{c, n, 1, 1}, Vertex{d, n, 0, 1}
	return [Triangle{va, vb, vc}, Triangle{va, vc, vd}]!
}
