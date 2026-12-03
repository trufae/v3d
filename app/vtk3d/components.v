module main

import math
import v3d

enum ComponentMode {
	object
	triangle
	edge
	vertex
}

fn (mode ComponentMode) label() string {
	return match mode {
		.object { 'Object' }
		.triangle { 'Triangle' }
		.edge { 'Edge' }
		.vertex { 'Vertex' }
	}
}

struct Component {
	triangle int = -1
	corner   int
}

fn triangle_corners(t v3d.Triangle) [3]v3d.Vertex {
	return [t.a, t.b, t.c]!
}

fn (mut e Editor) set_component_mode(mode ComponentMode) {
	e.component_mode = mode
	e.component = Component{}
	e.redraw(true)
}

fn projected_distance(x f32, y f32, a v3d.Projection, b v3d.Projection) f32 {
	dx, dy := b.x - a.x, b.y - a.y
	length := dx * dx + dy * dy
	t := if length > 0 {
		math.clamp(((x - a.x) * dx + (y - a.y) * dy) / length, f32(0), f32(1))
	} else {
		f32(0)
	}
	off_x, off_y := x - (a.x + t * dx), y - (a.y + t * dy)
	return off_x * off_x + off_y * off_y
}

fn (mut e Editor) pick_component(index int, x int, y int) {
	e.component = Component{}
	triangle := e.frame.triangle_at(x, y) or { return }
	item := e.project.entities[index]
	mesh := item.mesh()
	if triangle >= mesh.triangles.len { return }
	if e.component_mode == .triangle {
		e.component = Component{ triangle: triangle }
		return
	}
	corners := triangle_corners(mesh.triangles[triangle])
	mut best := math.max_f32
	for i, corner in corners {
		p := e.frame.project(e.project.world_point(item, corner.position)) or { continue }
		q := if e.component_mode == .edge {
			next := corners[(i + 1) % 3]
			e.frame.project(e.project.world_point(item, next.position)) or { continue }
		} else {
			p
		}
		distance := projected_distance(f32(x) + 0.5, f32(y) + 0.5, p, q)
		if distance < best {
			best = distance
			e.component = Component{triangle, i}
		}
	}
}

fn (e &Editor) picked_triangle() ?v3d.Triangle {
	if e.selected < 0 || e.component.triangle < 0 { return none }
	mesh := e.project.entities[e.selected].mesh()
	return mesh.triangles[e.component.triangle] or { none }
}

fn (mut e Editor) move_component(delta v3d.Vec3) {
	t := e.picked_triangle() or { return }
	item := e.project.entities[e.selected]
	parent_delta := e.project.parent_space_delta(item, delta) or { return }
	local := item.transform.local_vector(parent_delta) or { return }
	corners := triangle_corners(t)
	points := match e.component_mode {
		.vertex { [corners[e.component.corner].position] }
		.edge {
			[corners[e.component.corner].position, corners[(e.component.corner + 1) % 3].position]
		}
		.triangle { [t.a.position, t.b.position, t.c.position] }
		.object { return }
	}
	mesh := item.mesh()
	mut geometry := []v3d.Triangle{cap: mesh.triangles.len}
	for face in mesh.triangles {
		old := triangle_corners(face)
		mut positions := [old[0].position, old[1].position, old[2].position]!
		mut moved := false
		for i, p in positions {
			if p in points {
				positions[i] = p + local
				moved = true
			}
		}
		if !moved {
			geometry << face
			continue
		}
		n := (positions[1] - positions[0]).cross(positions[2] - positions[0]).normalized()
		geometry << v3d.Triangle{v3d.Vertex{positions[0], n, old[0].u, old[0].v}, v3d.Vertex{positions[1], n, old[1].u, old[1].v}, v3d.Vertex{positions[2], n, old[2].u, old[2].v}}
	}
	e.record_drag_edit('Move ${e.component_mode.label()}')
	e.project.entities[e.selected].geometry = geometry
	e.changed()
}

fn (mut e Editor) extrude_triangle(distance f32) ! {
	if e.component_mode != .triangle { return error('Select a triangle in Triangle mode') }
	t := e.picked_triangle() or { return error('Select a triangle to extrude') }
	n := (t.b.position - t.a.position).cross(t.c.position - t.a.position).normalized()
	if n == v3d.Vec3{} || distance == 0 {
		return error('Extrusion needs a triangle with area and a nonzero distance')
	}
	mut geometry := e.project.entities[e.selected].mesh().triangles.clone()
	corners := triangle_corners(t)
	mut cap := [3]v3d.Vertex{}
	for i, old in corners {
		cap[i] = v3d.Vertex{old.position + n.scale(distance), n, old.u, old.v}
	}
	geometry[e.component.triangle] = v3d.Triangle{cap[0], cap[1], cap[2]}
	for i, a in corners {
		j := (i + 1) % 3
		side := quad(a.position, corners[j].position, cap[j].position, cap[i].position)
		geometry << side[0]
		geometry << side[1]
	}
	e.record_edit('Extrude Triangle')
	e.project.entities[e.selected].geometry = geometry
	e.changed()
}

fn (mut e Editor) boolean_selection(op BooleanOp) ! {
	selected := e.selected_indices()
	if selected.len != 2 || e.selected < 0 {
		return error('Ctrl+click to select exactly two solid meshes. The last selected mesh is A.')
	}
	a_index := e.selected
	b_index := if selected[0] == a_index { selected[1] } else { selected[0] }
	a, b := e.project.entities[a_index], e.project.entities[b_index]
	if !a.kind.is_mesh() || !b.kind.is_mesh() {
		return error('Boolean operations require two solid meshes')
	}
	result := boolean_mesh(e.project.world_mesh(a), e.project.world_mesh(b), op)!
	position := e.project.world_position(a)
	id := e.project.next_id()
	e.record_edit('Boolean ${op.str().capitalize()}')
	e.project.entities << Entity{
		...a
		id:        id
		kind:      .mesh
		name:      '${a.name} (${op})'
		parent:    0
		hidden:    false
		transform: v3d.Transform{ position: position }
		geometry:  result.transformed(v3d.Transform{ position: position.scale(-1) }).triangles
	}
	if tex := e.textures[a.id] { e.textures[id] = tex }
	e.project.entities[a_index].hidden = true
	e.project.entities[b_index].hidden = true
	e.select(e.project.entities.len - 1)
	e.changed()
}
