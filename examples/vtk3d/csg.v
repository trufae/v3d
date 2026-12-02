module main

import math
import v3d

const csg_epsilon = f32(0.00001)

enum BooleanOp {
	union
	difference
	intersection
}

struct SolidPlane {
	normal v3d.Vec3
	offset f32
}

struct Polygon {
	vertices []v3d.Vertex
	plane    SolidPlane
}

struct SplitPolygons {
mut:
	front    []Polygon
	back     []Polygon
	coplanar []Polygon
}

fn (plane SolidPlane) split(poly Polygon, mut halves SplitPolygons, building bool) {
	mut front, mut back := false, false
	for vertex in poly.vertices {
		d := plane.normal.dot(vertex.position) - plane.offset
		front = front || d > csg_epsilon
		back = back || d < -csg_epsilon
	}
	if !front && !back {
		if building {
			halves.coplanar << poly
		} else if plane.normal.dot(poly.plane.normal) > 0 {
			halves.front << poly
		} else {
			halves.back << poly
		}
		return
	}
	if !back {
		halves.front << poly
		return
	}
	if !front {
		halves.back << poly
		return
	}
	mut a, mut b := []v3d.Vertex{}, []v3d.Vertex{}
	for i, vertex in poly.vertices {
		j := (i + 1) % poly.vertices.len
		other := poly.vertices[j]
		d := plane.normal.dot(vertex.position) - plane.offset
		next := plane.normal.dot(other.position) - plane.offset
		if d >= -csg_epsilon { a << vertex }
		if d <= csg_epsilon { b << vertex }
		if (d > csg_epsilon && next < -csg_epsilon) || (d < -csg_epsilon && next > csg_epsilon) {
			cut := interpolate_corner(vertex, other, d / (d - next))
			a << cut
			b << cut
		}
	}
	if a.len >= 3 { halves.front << Polygon{a, poly.plane} }
	if b.len >= 3 { halves.back << Polygon{b, poly.plane} }
}

fn interpolate_corner(a v3d.Vertex, b v3d.Vertex, t f32) v3d.Vertex {
	return v3d.Vertex{a.position + (b.position - a.position).scale(t), (a.normal + (b.normal - a.normal).scale(t)).normalized(), a.u + (b.u - a.u) * t, a.v + (b.v - a.v) * t}
}

struct SolidNode {
mut:
	plane    SolidPlane
	polygons []Polygon
	front    int = -1
	back     int = -1
}

struct SolidTree {
mut:
	nodes []SolidNode
}

fn (mut tree SolidTree) build(index int, polygons []Polygon) {
	if polygons.len == 0 { return }
	if tree.nodes[index].plane.normal == v3d.Vec3{} {
		tree.nodes[index].plane = polygons[0].plane
	}
	plane := tree.nodes[index].plane
	mut halves := SplitPolygons{}
	for poly in polygons { plane.split(poly, mut halves, true) }
	tree.nodes[index].polygons << halves.coplanar
	if halves.front.len > 0 {
		if tree.nodes[index].front < 0 {
			tree.nodes[index].front = tree.nodes.len
			tree.nodes << SolidNode{}
		}
		tree.build(tree.nodes[index].front, halves.front)
	}
	if halves.back.len > 0 {
		if tree.nodes[index].back < 0 {
			tree.nodes[index].back = tree.nodes.len
			tree.nodes << SolidNode{}
		}
		tree.build(tree.nodes[index].back, halves.back)
	}
}

fn (tree &SolidTree) clip(index int, polygons []Polygon) []Polygon {
	if polygons.len == 0 || tree.nodes[index].plane.normal == v3d.Vec3{} { return polygons.clone() }
	node := tree.nodes[index]
	mut halves := SplitPolygons{}
	for poly in polygons { node.plane.split(poly, mut halves, false) }
	mut kept := if node.front >= 0 { tree.clip(node.front, halves.front) } else { halves.front }
	if node.back >= 0 { kept << tree.clip(node.back, halves.back) }
	return kept
}

fn (mut tree SolidTree) clip_to(other &SolidTree) {
	for mut node in tree.nodes { node.polygons = other.clip(0, node.polygons) }
}

fn (mut tree SolidTree) invert() {
	for mut node in tree.nodes {
		node.plane = SolidPlane{node.plane.normal.scale(-1), -node.plane.offset}
		node.front, node.back = node.back, node.front
		for i, poly in node.polygons {
			mut vertices := []v3d.Vertex{cap: poly.vertices.len}
			for j := poly.vertices.len - 1; j >= 0; j-- {
				v := poly.vertices[j]
				vertices << v3d.Vertex{v.position, v.normal.scale(-1), v.u, v.v}
			}
			node.polygons[i] = Polygon{vertices, SolidPlane{poly.plane.normal.scale(-1), -poly.plane.offset}}
		}
	}
}

fn (tree &SolidTree) polygons() []Polygon {
	mut result := []Polygon{}
	for node in tree.nodes { result << node.polygons }
	return result
}

fn point_cell(p v3d.Vec3) [3]i64 {
	return [i64(math.round(p.x / csg_epsilon)), i64(math.round(p.y / csg_epsilon)),
		i64(math.round(p.z / csg_epsilon))]!
}

fn point_key(p v3d.Vec3) string {
	cell := point_cell(p)
	return '${cell[0]},${cell[1]},${cell[2]}'
}

fn nearby_point(points map[string]v3d.Vec3, p v3d.Vec3) ?v3d.Vec3 {
	cell := point_cell(p)
	for dx in -1 .. 2 {
		for dy in -1 .. 2 {
			for dz in -1 .. 2 {
				key := '${cell[0] + dx},${cell[1] + dy},${cell[2] + dz}'
				if candidate := points[key] {
					delta := candidate - p
					if delta.dot(delta) <= csg_epsilon * csg_epsilon { return candidate }
				}
			}
		}
	}
	return none
}

fn solid_polygons(mesh v3d.Mesh) ![]Polygon {
	if mesh.triangles.len == 0 { return error('Each operand needs a closed mesh') }
	mut edge_counts := map[string]int{}
	mut winding := map[string]int{}
	mut polygons := []Polygon{cap: mesh.triangles.len}
	origin := mesh.triangles[0].a.position
	mut volume := f64(0)
	for t in mesh.triangles {
		normal := (t.b.position - t.a.position).cross(t.c.position - t.a.position).normalized()
		if normal == v3d.Vec3{} {
			return error('Boolean operands cannot have degenerate triangles')
		}
		vertices := [t.a, t.b, t.c]
		keys := vertices.map(point_key(it.position))
		for i in 0 .. 3 {
			a, b := keys[i], keys[(i + 1) % 3]
			if a == b { return error('Boolean operand contains collapsed edges') }
			edge := if a < b { '${a}:${b}' } else { '${b}:${a}' }
			edge_counts[edge]++
			winding[edge] += if a < b { 1 } else { -1 }
		}
		polygons << Polygon{vertices, SolidPlane{normal, normal.dot(t.a.position)}}
		volume += f64((t.a.position - origin).dot((t.b.position - origin).cross(t.c.position - origin)))
	}
	for edge, count in edge_counts {
		if count != 2 || winding[edge] != 0 {
			return error('Boolean operands must be closed meshes with consistent winding')
		}
	}
	if volume <= 0 {
		return error('Boolean operands must enclose a volume with outward-facing triangles')
	}
	return polygons
}

fn boolean_mesh(a v3d.Mesh, b v3d.Mesh, operation BooleanOp) !v3d.Mesh {
	box_a := a.bounds() or { return error('The active mesh is empty') }
	box_b := b.bounds() or { return error('The other mesh is empty') }
	span_a := (box_a.max - box_a.min).length()
	span_b := (box_b.max - box_b.min).length()
	span := math.max(span_a, span_b)
	if span <= 0 || !math.is_finite(span) { return error('Invalid Boolean operand bounds') }
	origin := (box_a.min + box_a.max).scale(0.5)
	normalize := v3d.Transform{ position: origin.scale(-1 / span), scale: 1 / span }
	mut left := SolidTree{ nodes: [SolidNode{}] }
	mut right := SolidTree{ nodes: [SolidNode{}] }
	left.build(0, solid_polygons(a.transformed(normalize))!)
	right.build(0, solid_polygons(b.transformed(normalize))!)
	match operation {
		.union, .difference {
			if operation == .difference { left.invert() }
			left.clip_to(&right)
			right.clip_to(&left)
			right.invert()
			right.clip_to(&left)
			right.invert()
			left.build(0, right.polygons())
			if operation == .difference { left.invert() }
		}
		.intersection {
			left.invert()
			right.clip_to(&left)
			right.invert()
			left.clip_to(&right)
			right.clip_to(&left)
			left.build(0, right.polygons())
			left.invert()
		}
	}
	result := triangulate_solid(left.polygons())
	if result.triangles.len > 0 {
		solid_polygons(result) or { return error('Boolean could not produce a closed solid. ${err.msg()}') }
	}
	return result.transformed(v3d.Transform{ position: origin, scale: span })
}

struct EdgeCut {
	t     f32
	point v3d.Vec3
}

// Match cuts along neighboring edges before making triangles so the output can
// be edited or used as an operand again.
fn triangulate_solid(polygons []Polygon) v3d.Mesh {
	mut points := map[string]v3d.Vec3{}
	mut positions := []v3d.Vec3{}
	for poly in polygons {
		for v in poly.vertices {
			key := point_key(v.position)
			if key in points { continue }
			if common := nearby_point(points, v.position) {
				points[key] = common
			} else {
				points[key] = v.position
				positions << v.position
			}
		}
	}
	mut triangles := []v3d.Triangle{}
	for poly in polygons {
		mut boundary := []v3d.Vertex{}
		for i, a in poly.vertices {
			b := poly.vertices[(i + 1) % poly.vertices.len]
			start := points[point_key(a.position)]
			end := points[point_key(b.position)]
			delta := end - start
			length_sq := delta.dot(delta)
			if length_sq <= csg_epsilon * csg_epsilon { continue }
			boundary << v3d.Vertex{start, a.normal, a.u, a.v}
			mut cuts := []EdgeCut{}
			for point in positions {
				offset := point - start
				t := offset.dot(delta) / length_sq
				if t <= 0 || t >= 1 || point == start || point == end { continue }
				away := offset - delta.scale(t)
				if away.dot(away) <= csg_epsilon * csg_epsilon * 0.25 { cuts << EdgeCut{t, point} }
			}
			cuts.sort(a.t < b.t)
			for cut in cuts {
				v := interpolate_corner(a, b, cut.t)
				boundary << v3d.Vertex{cut.point, v.normal, v.u, v.v}
			}
		}
		if boundary.len < 3 { continue }
		if boundary.len == 3 {
			triangles << v3d.Triangle{boundary[0], boundary[1], boundary[2]}
			continue
		}
		mut p := v3d.Vec3{}
		mut n := v3d.Vec3{}
		mut u, mut v := f32(0), f32(0)
		for corner in boundary {
			p = p + corner.position
			n = n + corner.normal
			u += corner.u
			v += corner.v
		}
		count := f32(boundary.len)
		center := v3d.Vertex{p.scale(1 / count), n.normalized(), u / count, v / count}
		for i, corner in boundary {
			triangles << v3d.Triangle{center, corner, boundary[(i + 1) % boundary.len]}
		}
	}
	return v3d.Mesh{ triangles: triangles }
}
