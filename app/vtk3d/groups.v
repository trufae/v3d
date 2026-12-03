module main

import v3d

fn (p &Project) entity_index(id u32) int {
	for i, item in p.entities {
		if item.id == id { return i }
	}
	return -1
}

fn (p &Project) parents(item &Entity) []Entity {
	mut parents := []Entity{}
	mut id := item.parent
	for id != 0 && parents.len < p.entities.len {
		index := p.entity_index(id)
		if index < 0 { break }
		parent := p.entities[index]
		parents << parent
		id = parent.parent
	}
	return parents
}

fn (p &Project) world_mesh(item &Entity) v3d.Mesh {
	mut mesh := item.mesh().transformed(item.transform)
	for parent in p.parents(item) {
		mesh = mesh.transformed(parent.transform)
	}
	return mesh
}

fn (p &Project) world_position(item &Entity) v3d.Vec3 {
	return p.world_point(item, v3d.Vec3{})
}

fn (p &Project) world_point(item &Entity, point v3d.Vec3) v3d.Vec3 {
	mut result := item.transform.point(point)
	for parent in p.parents(item) {
		result = parent.transform.point(result)
	}
	return result
}

fn (p &Project) parent_space_delta(item &Entity, delta v3d.Vec3) ?v3d.Vec3 {
	mut result := delta
	parents := p.parents(item)
	for i := parents.len - 1; i >= 0; i-- {
		result = parents[i].transform.local_vector(result)?
	}
	return result
}

fn (p &Project) visible(item &Entity) bool {
	return !item.hidden && !p.parents(item).any(it.hidden)
}

fn (p &Project) next_id() u32 {
	mut ids := map[u32]bool{}
	for item in p.entities { ids[item.id] = true }
	mut id := u32(1)
	for (id in ids) { id++ }
	return id
}

struct OutlinerRow {
	index int
	depth int
}

fn (p &Project) outliner_rows() []OutlinerRow {
	mut children := map[u32][]int{}
	for index, item in p.entities { children[item.parent] << index }
	mut rows := []OutlinerRow{cap: p.entities.len}
	append_outliner(p.entities, children, 0, 0, mut rows)
	return rows
}

fn append_outliner(items []Entity, children map[u32][]int, id u32, depth int, mut rows []OutlinerRow) {
	for index in children[id] {
		rows << OutlinerRow{index, depth}
		if items[index].kind == .group {
			append_outliner(items, children, items[index].id, depth + 1, mut rows)
		}
	}
}

fn (e &Editor) selected_indices() []int {
	mut indices := []int{}
	for i, item in e.project.entities {
		if i == e.selected || item.id in e.multi { indices << i }
	}
	return indices
}

fn (mut e Editor) toggle_selected(index int) {
	if index < 0 { return }
	id := e.project.entities[index].id
	if index == e.selected {
		e.selected = -1
		for i, item in e.project.entities {
			if item.id in e.multi {
				e.multi.delete(item.id)
				e.selected = i
				break
			}
		}
	} else if id in e.multi {
		e.multi.delete(id)
	} else {
		if e.selected >= 0 { e.multi[e.project.entities[e.selected].id] = true }
		e.selected = index
	}
	e.component = Component{}
	e.inspector_top = 0
	e.reveal_selection()
	e.redraw(false)
}

fn (mut e Editor) group_selection() ! {
	indices := e.selected_indices()
	if indices.len < 2 { return error('Select two or more siblings with Ctrl+click') }
	parent := e.project.entities[indices[0]].parent
	mut center := v3d.Vec3{}
	for index in indices {
		item := e.project.entities[index]
		if item.parent != parent { return error('Select objects from the same group level') }
		center = center + item.transform.position
	}
	center = center.scale(f32(1) / indices.len)
	id := e.project.next_id()
	e.record_edit('Group Objects')
	for index in indices {
		e.project.entities[index].parent = id
		e.project.entities[index].transform.position = e.project.entities[index].transform.position - center
	}
	e.project.entities << Entity{
		id:        id
		name:      'Group ${id}'
		kind:      .group
		parent:    parent
		transform: v3d.Transform{ position: center }
	}
	e.select(e.project.entities.len - 1)
	e.changed()
}

// Flatten one group while preserving exact child geometry, including shear.
fn (mut e Editor) ungroup_selection() ! {
	if e.selected < 0 || e.project.entities[e.selected].kind != .group {
		return error('Select a group to ungroup')
	}
	index := e.selected
	group := e.project.entities[index]
	mut children := []u32{}
	for item in e.project.entities {
		if item.parent == group.id { children << item.id }
	}
	e.record_edit('Ungroup ${group.name}')
	for id in children { e.project.rebase(id, group.parent, [group.transform], group.hidden) }
	e.project.entities.delete(index)
	e.select(if children.len == 0 { -1 } else { e.project.entity_index(children[0]) })
	e.changed()
}

fn (mut p Project) rebase(id u32, parent u32, transforms []v3d.Transform, hidden bool) {
	index := p.entity_index(id)
	mut item := p.entities[index]
	mut position := item.transform.position
	for transform in transforms { position = transform.point(position) }
	if item.kind == .group {
		mut children := []u32{}
		for child in p.entities {
			if child.parent == id { children << child.id }
		}
		mut relative := [item.transform]
		relative << transforms
		relative << v3d.Transform{ position: position.scale(-1) }
		for child in children {
			p.rebase(child, id, relative, false)
		}
	} else if item.kind.is_mesh() {
		mut mesh := item.mesh().transformed(item.transform)
		for transform in transforms { mesh = mesh.transformed(transform) }
		item.geometry = mesh.transformed(v3d.Transform{ position: position.scale(-1) }).triangles
	}
	item.transform = v3d.Transform{ position: position }
	item.parent = parent
	item.hidden = item.hidden || hidden
	p.entities[index] = item
}
