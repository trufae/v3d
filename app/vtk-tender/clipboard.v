module main

import json2
import v3d

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

@[heap]
struct ObjectClipboard {
	items    []Entity
	textures map[u32]v3d.Texture
}

fn (mut e Editor) clipboard_action(action Action, mut app vtk.App) {
	if action == .paste {
		clip := read_object_clipboard(app) or {
			app.notify('The clipboard has no VTK Tender objects', 1800)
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
	count := object_count(selection.entities.len)
	$if vtk_tender_shared ? {
		// The C API exposes text. Reuse the versioned object bundle format.
		app.clipboard_set(json2.encode(ObjectBundle{version: 1, objects: selection.entities}))
	} $else {
		mut textures := map[u32]v3d.Texture{}
		for item in selection.entities {
			if tex := e.textures[item.id] { textures[item.id] = tex }
		}
		app.clipboard_set_with('VTK Tender selection (${count})', &ObjectClipboard{
			items: selection.entities
			textures: textures
		})
	}

	if action == .cut {
		e.delete_selected('Cut Objects')
		app.notify('Cut ${count}', 1800)
	} else {
		app.notify('Copied ${count}', 1800)
	}
}

fn read_object_clipboard(app &vtk.App) ?&ObjectClipboard {
	$if vtk_tender_shared ? {
		bundle := json2.decode[ObjectBundle](app.clipboard_text()) or { return none }
		if bundle.version != 1 || bundle.objects.len == 0 { return none }
		textures := validate_entities(bundle.objects) or { return none }
		return &ObjectClipboard{items: bundle.objects, textures: textures}
	} $else {
		return app.clipboard_data[ObjectClipboard]()
	}
}

fn object_count(count int) string {
	return if count == 1 { '1 object' } else { '${count} objects' }
}
