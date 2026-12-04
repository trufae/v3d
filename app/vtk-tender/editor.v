module main

import os
import v3d

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

enum Tool {
	select
	move
	rotate
	scale
}

enum ScaleAxis {
	all
	x
	y
	z
}

@[heap]
struct Editor {
mut:
	project        Project
	textures       map[u32]v3d.Texture
	path           string
	history        EditHistory
	selected       int = -1
	multi          map[u32]bool
	component_mode ComponentMode
	component      Component
	scale_axis     ScaleAxis
	outliner_top   int
	tool           Tool
	render_tab     bool
	inspector_top  int
	frame          v3d.Frame
	frame_dirty    bool     = true
	window         &vtk.Ctl = unsafe { nil }
	canvas         &vtk.Ctl = unsafe { nil }
	drag           Drag
}

fn new_editor(path ?string) !&Editor {
	mut editor := &Editor{}
	if filename := path {
		project, textures := load_project(filename)!
		editor.set_project(project, textures, os.abs_path(filename))
	} else {
		editor.set_project(new_project(true), {
			u32(2): checker_texture
		}, '')
	}
	return editor
}

fn (mut e Editor) set_project(project Project, textures map[u32]v3d.Texture, path string) {
	e.project = project
	e.textures = textures.clone()
	e.path = path
	e.history = EditHistory{}
	e.selected = if project.entities.len > 0 { 0 } else { -1 }
	e.multi.clear()
	e.component = Component{}
	e.drag = Drag{}
	e.outliner_top = 0
	e.inspector_top = 0
	e.frame_dirty = true
}

fn (mut e Editor) mount(mut app vtk.App) {
	mut window := app.window('', 104, 35)
	e.window = window
	e.make_menus(mut window)
	key := fn [mut e] (mut _ vtk.Ctl, event vtk.Event, mut app vtk.App) bool {
		return e.handle_key(event, mut app)
	}
	close := fn [mut e] (mut _ vtk.Ctl, mut app vtk.App) bool {
		return e.confirm_replacement(mut app)
	}
	paint := fn [mut e] (mut canvas vtk.Ctl, mut screen vtk.Screen) {
		e.paint(canvas.content_rect(), mut screen)
	}
	mouse := fn [mut e] (mut canvas vtk.Ctl, event vtk.Event, mut app vtk.App) bool {
		return e.handle_mouse(canvas, event, mut app)
	}
	canvas_key := fn [mut e] (mut _ vtk.Ctl, event vtk.Event, mut app vtk.App) bool {
		// VTK offers Ctrl+C to the focused canvas before handling text copy.
		return event.kind == .key && event.ctrl && event.key in [int(`c`), int(`C`)]
			&& e.handle_key(event, mut app)
	}
	$if vtk_tender_shared ? {
		window.on_key(key)
		window.on_close(close)
		e.canvas = window.add_editor_canvas(paint, mouse, canvas_key)
	} $else {
		window.keyfn = key
		window.closing = close
		mut canvas := vtk.canvas(1, 1, paint)
		canvas.expand = true
		canvas.focusable = true
		canvas.mouse_capture = true
		canvas.mousefn = mouse
		canvas.keyfn = canvas_key
		window.add(mut canvas)
		e.canvas = canvas
	}
	e.refresh_title()
	app.set_focus(e.canvas)
}

fn (mut e Editor) refresh_title() {
	name := if e.path == '' { 'Untitled' } else { os.file_name(e.path) }
	mark := if e.modified() { '*' } else { '' }
	title := '${app_info.name}  /  ${name}${mark}'
	if e.window.text() != title { e.window.set_text(title) }
}

fn (mut e Editor) redraw(view_changed bool) {
	e.frame_dirty = e.frame_dirty || view_changed
	e.canvas.invalidate_paint()
}

fn (mut e Editor) changed() {
	e.refresh_title()
	e.redraw(true)
}

fn (mut e Editor) select(index int) {
	if index == e.selected && e.multi.len == 0 {
		return
	}
	e.selected = index
	e.multi.clear()
	e.component = Component{}
	if !e.render_tab {
		e.inspector_top = 0
	}
	e.reveal_selection()
	e.redraw(false)
}

fn (mut e Editor) reveal_selection() {
	rows := editor_layout(e.canvas.content_rect()).outliner_rows()
	if rows > 0 && e.selected >= 0 {
		mut index := -1
		for i, row in e.project.outliner_rows() {
			if row.index == e.selected {
				index = i
				break
			}
		}
		top := e.outliner_start(rows)
		if index >= 0 && index < top {
			e.outliner_top = index
		} else if index >= top + rows {
			e.outliner_top = index - rows + 1
		}
	}
}

fn (mut e Editor) add(kind Primitive) {
	e.add_shape(kind, 6)
}

fn (mut e Editor) add_shape(kind Primitive, sides int) {
	id := e.project.next_id()
	label := kind.label()
	name := if e.project.entities.any(it.name == label) { '${label} ${id}' } else { label }
	focus := e.project.orbit.target
	position := match kind {
		.light { v3d.vec3(focus.x + 1, focus.y + 1.65, focus.z + 1.5) }
		.plane { v3d.vec3(focus.x, 0, focus.z) }
		else { focus }
	}
	e.record_edit('Add ${label}')
	e.project.entities << Entity{
		id:        id
		name:      name
		kind:      kind
		sides:     sides
		rgb:       if kind == .fog_point { 0xb8cbe5 } else { 0xffffff }
		transform: v3d.Transform{
			position: position
			scale:    if kind == .plane {
				f32(8)
			} else {
				f32(1)
			}
		}
	}
	e.select(e.project.entities.len - 1)
	e.changed()
}

fn (mut e Editor) delete_selected(label string) {
	if e.selected < 0 {
		return
	}
	removed := e.selection_tree()
	e.record_edit(label)
	e.project.entities = e.project.entities.filter(it.id !in removed)
	for id, _ in removed { e.textures.delete(id) }
	e.select(-1)
	if !e.render_tab {
		e.inspector_top = 0
	}
	e.changed()
}

fn (e &Editor) selection_tree() map[u32]bool {
	mut ids := map[u32]bool{}
	for index in e.selected_indices() { ids[e.project.entities[index].id] = true }
	for row in e.project.outliner_rows() {
		item := e.project.entities[row.index]
		if item.parent in ids { ids[item.id] = true }
	}
	return ids
}
