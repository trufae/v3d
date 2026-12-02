module main

import v3d
import vtk

@[heap]
struct ObjectClipboard {
	items    []Entity
	textures map[u32]v3d.Texture
}

fn (mut e Editor) clipboard_action(action Action, mut app vtk.App) {
	if action == .paste {
		clip := app.clipboard_data[ObjectClipboard]() or {
			app.notify('The clipboard has no VTK3D objects', 1800)
			return
		}
		e.append_objects(clip.items, clip.textures, 'Paste Objects')
		app.notify('Pasted ${object_count(clip.items.len)}', 1800)
		return
	}
	if e.component_mode != .object {
		app.notify('Switch to Object Selection (4) to cut or copy', 2200)
		return
	}
	if e.selected < 0 {
		app.notify('Select objects to cut or copy', 1800)
		return
	}
	selection := e.object_selection()
	mut textures := map[u32]v3d.Texture{}
	for item in selection.entities {
		if tex := e.textures[item.id] { textures[item.id] = tex }
	}
	count := object_count(selection.entities.len)
	app.clipboard_set_with('VTK3D selection (${count})', &ObjectClipboard{
		items:    selection.entities
		textures: textures
	})
	if action == .cut {
		e.delete_selected('Cut Objects')
		app.notify('Cut ${count}', 1800)
	} else {
		app.notify('Copied ${count}', 1800)
	}
}

fn object_count(count int) string {
	return if count == 1 { '1 object' } else { '${count} objects' }
}
