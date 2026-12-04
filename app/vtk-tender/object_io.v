module main

import json2
import os
import v3d

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

struct ObjectBundle {
mut:
	version int
	objects []Entity
}

fn (e &Editor) object_selection() Project {
	ids := e.selection_tree()
	mut result := Project{ version: scene_version, entities: e.project.entities.filter(it.id in ids) }
	for item in result.entities.clone() {
		if item.parent != 0 && item.parent !in ids {
			parents := e.project.parents(item)
			result.rebase(item.id, 0, parents.map(it.transform), parents.any(it.hidden))
		}
	}
	return result
}

fn save_objects(path string, items []Entity) ! {
	save_atomic(path, json2.encode(ObjectBundle{ version: 1, objects: items }, prettify: true) + '\n')!
}

fn load_objects(path string) !([]Entity, map[u32]v3d.Texture) {
	if os.file_ext(path).to_lower() == '.obj' {
		mesh := read_obj(os.read_file(path)!)!
		name := os.file_name(path).trim_string_right(os.file_ext(path))
		items := [Entity{ id: 1, name: name, kind: .mesh, geometry: mesh.triangles }]
		return items, validate_entities(items)!
	}
	bundle := json2.decode[ObjectBundle](os.read_file(path)!)!
	if bundle.version != 1 || bundle.objects.len == 0 {
		return error('Unsupported or empty .vtk3obj bundle')
	}
	return bundle.objects, validate_entities(bundle.objects)!
}

fn (mut e Editor) append_objects(items []Entity, textures map[u32]v3d.Texture, label string) {
	if items.len == 0 { return }
	mut used := map[u32]bool{}
	for item in e.project.entities { used[item.id] = true }
	mut mapping := map[u32]u32{}
	mut next := u32(1)
	for item in items {
		for (next in used) { next++ }
		mapping[item.id] = next
		next++
	}
	first := e.project.entities.len
	e.record_edit(label)
	for item in items {
		id := mapping[item.id]
		e.project.entities << Entity{ ...item, id: id, parent: mapping[item.parent] }
		if tex := textures[item.id] { e.textures[id] = tex }
	}
	mut roots := []int{}
	for i, item in items {
		if item.parent == 0 { roots << first + i }
	}
	if roots.len > 0 {
		e.select(roots[0])
		for index in roots[1..] { e.toggle_selected(index) }
	}
	e.changed()
}

fn (mut e Editor) object_file(action Action, mut app vtk.App) {
	if action == .import_object {
		path := app.file_pick_for(e.window, e.directory()) or { return }
		items, textures := load_objects(path) or {
			app.msgbox_for(e.window, 'Import Object', err.msg())
			return
		}
		e.append_objects(items, textures, 'Import Objects')
		app.notify('Imported ${os.file_name(path)}', 2000)
		return
	}
	if e.selected < 0 {
		app.notify('Select at least one object to export', 2200)
		return
	}
	selection := e.object_selection()
	obj := action == .export_obj
	extension := if obj { '.obj' } else { '.vtk3obj' }
	title := if obj { 'Export Wavefront OBJ' } else { 'Export Object Bundle' }
	path := e.choose_destination(mut app, title, os.join_path(e.directory(), 'objects' + extension), extension) or { return }
	if obj {
		write_obj(path, &selection) or {
			app.msgbox_for(e.window, title, err.msg())
			return
		}
	} else {
		save_objects(path, selection.entities) or {
			app.msgbox_for(e.window, title, err.msg())
			return
		}
	}
	app.notify('Exported ${os.file_name(path)}', 2000)
}
