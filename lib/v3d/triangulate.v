module v3d

// triangulate splits a simple planar polygon into triangles in its original
// winding order. It preserves UVs and supplied normals and fills in missing
// normals from the polygon. Omit the repeated closing vertex.
pub fn triangulate(vertices []Vertex) ![]Triangle {
	if vertices.len < 3 { return error('A face needs at least three vertices') }
	origin := vertices[0].position
	mut area := Vec3{}
	for i in 1 .. vertices.len - 1 {
		area = area + (vertices[i].position - origin).cross(vertices[i + 1].position - origin)
	}
	normal := area.normalized()
	if normal == Vec3{} { return error('A face has zero area') }
	mut polygon := vertices.map(Vertex{it.position, if it.normal == Vec3{} {
		normal
	} else {
		it.normal
	}, it.u, it.v})
	// Already triangulated meshes retain their exact vertex order.
	if polygon.len == 3 { return [Triangle{polygon[0], polygon[1], polygon[2]}] }
	mut result := []Triangle{cap: vertices.len - 2}
	// Remove convex ears containing no other corner in the face plane.
	for polygon.len >= 3 {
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
				result << Triangle{a, b, c}
				polygon.delete(i)
				found = true
				break
			}
		}
		if !found { return error('Cannot triangulate face with overlapping or invalid edges') }
	}
	return result
}

fn orientation(a Vec3, b Vec3, c Vec3, normal Vec3) f32 {
	return (b - a).cross(c - a).dot(normal)
}
