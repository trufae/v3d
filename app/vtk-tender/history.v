module main

import v3d

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

const history_limit = 64

struct EditState {
	entities       []Entity
	textures       map[u32]v3d.Texture
	render         RenderSettings
	selected       int
	multi          map[u32]bool
	component_mode ComponentMode
	component      Component
}

struct HistoryEntry {
	label    string
	revision u64
	state    EditState
}

struct EditHistory {
mut:
	undo           []HistoryEntry
	redo           []HistoryEntry
	revision       u64
	next_revision  u64
	saved_revision u64
}

fn (e &Editor) modified() bool {
	return e.history.revision != e.history.saved_revision
}

fn (e &Editor) history_entry(label string) HistoryEntry {
	return HistoryEntry{
		label:    label
		revision: e.history.revision
		state:    EditState{
			// Mesh edits replace their arrays, and textures are immutable.
			entities:       e.project.entities.clone()
			textures:       e.textures.clone()
			render:         e.project.render
			selected:       e.selected
			multi:          e.multi.clone()
			component_mode: e.component_mode
			component:      e.component
		}
	}
}

// Capture the state immediately before a successful edit mutates it.
fn (mut e Editor) record_edit(label string) {
	e.history.undo << e.history_entry(label)
	if e.history.undo.len > history_limit {
		e.history.undo.delete(0)
	}
	e.history.redo = []HistoryEntry{}
	e.history.next_revision++
	e.history.revision = e.history.next_revision
}

fn (mut e Editor) step_history(redo bool) bool {
	entry := if redo {
		if e.history.redo.len == 0 { return false }
		next := e.history.redo.pop()
		e.history.undo << e.history_entry(next.label)
		next
	} else {
		if e.history.undo.len == 0 { return false }
		previous := e.history.undo.pop()
		e.history.redo << e.history_entry(previous.label)
		previous
	}
	state := entry.state
	e.project.entities = state.entities
	e.textures = state.textures
	e.project.render = state.render
	e.selected = state.selected
	e.multi = state.multi
	e.component_mode = state.component_mode
	e.component = state.component
	e.history.revision = entry.revision
	e.drag = Drag{}
	e.inspector_top = 0
	e.reveal_selection()
	e.changed()
	return true
}

fn (mut e Editor) show_history(mut app vtk.App) {
	undo_count := e.history.undo.len
	redo_count := e.history.redo.len
	if undo_count + redo_count == 0 {
		app.notify('No scene edits yet', 1800)
		return
	}
	mut labels := []string{cap: undo_count + redo_count}
	for i in 0 .. undo_count {
		labels << 'Undo ${i + 1}  ${e.history.undo[undo_count - 1 - i].label}'
	}
	for i in 0 .. redo_count {
		labels << 'Redo ${i + 1}  ${e.history.redo[redo_count - 1 - i].label}'
	}
	choice := app.list_choice_for(e.window, 'Edit History', labels, 0)
	if choice < 0 { return }
	redo := choice >= undo_count
	steps := if redo { choice - undo_count + 1 } else { choice + 1 }
	for _ in 0 .. steps { e.step_history(redo) }
}
