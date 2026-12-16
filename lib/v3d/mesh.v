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
	vertices []Vertex
	indices  []u32
pub:
	triangles []Triangle // Direct triangle storage. Use triangle_at for either representation.
}

// indexed_mesh copies the vertex and index buffers once. Each triple is a triangle.
pub fn indexed_mesh(vertices []Vertex, indices []u32) !Mesh {
	validate_indices(vertices.len, indices)!
	return Mesh{ vertices: vertices.clone(), indices: indices.clone() }
}

fn validate_indices(count int, indices []u32) ! {
	if indices.len == 0 || indices.len % 3 != 0 { return error('expected index triples') }
	for i in indices {
		if u64(i) >= u64(count) { return error('vertex index out of range') }
	}
}

pub fn (m &Mesh) triangle_count() int {
	return m.triangles.len + m.indices.len / 3
}

pub fn (m &Mesh) triangle_at(index int) ?Triangle {
	if index < 0 || index >= m.triangle_count() { return none }
	return m.triangle(index)
}

@[inline]
fn (m &Mesh) triangle(index int) Triangle {
	if index < m.triangles.len { return m.triangles[index] }
	i := (index - m.triangles.len) * 3
	return Triangle{m.vertices[m.indices[i]], m.vertices[m.indices[i + 1]], m.vertices[m.indices[i + 2]]}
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
	if m.triangle_count() == 0 {
		return none
	}
	mut low := m.triangle(0).a.position
	mut high := low
	for i in 0 .. m.triangle_count() {
		t := m.triangle(i)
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
