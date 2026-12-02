module main

import vtk

fn editor_mouse(mut canvas vtk.Ctl, event vtk.Event, mut app vtk.App) bool {
	mut editor := canvas.context[Editor]() or { return false }
	if editor.drag.active && canvas.has_mouse_capture() {
		if !event.pressed && !event.motion {
			if editor.drag.deselect && !editor.drag.moved {
				editor.select(-1)
			}
			editor.drag = Drag{}
			return true
		}
		if event.pressed && event.motion && event.button == .left {
			editor.update_drag(event.x, event.y)
			return true
		}
	}
	if !event.pressed || event.motion {
		return false
	}
	layout := editor_layout(canvas.content_rect())
	x, y := event.x, event.y
	if event.button in [.wheel_up, .wheel_down] {
		steps := app.wheel_delta(event)
		if layout.viewport.contains(x, y) {
			editor.zoom(steps)
		} else if layout.outliner.contains(x, y) {
			rows := layout.outliner_rows()
			editor.outliner_top = vtk.clamp(editor.outliner_start(rows) + steps, 0, editor.project.entities.len - rows)
			editor.redraw(false)
		} else if layout.inspector.contains(x, y) {
			rows := layout.inspector.h - 1
			count := editor.inspector_fields().len
			editor.inspector_top = vtk.clamp(editor.inspector_start(rows, count) + steps, 0, count - rows)
			editor.redraw(false)
		} else {
			return false
		}
		return true
	}
	if event.button != .left {
		return false
	}
	editor.drag = Drag{}
	if layout.viewport.contains(x, y) {
		editor.begin_drag(layout.viewport, event)
		return true
	}
	if layout.toolbar.contains(x, y) {
		for button in shelf_buttons(layout.toolbar) {
			if button.area.contains(x, y) {
				if tool := button.tool {
					editor.tool = tool
					editor.redraw(false)
				} else if action := button.action {
					editor.run_action(action, mut app)
				}
				return true
			}
		}
	}
	if layout.outliner.contains(x, y) && y > layout.outliner.y {
		row := editor.outliner_start(layout.outliner_rows()) + y - layout.outliner.y - 1
		ordered := editor.project.outliner_rows()
		if row < ordered.len {
			index := ordered[row].index
			if event.ctrl || event.shift {
				editor.toggle_selected(index)
			} else {
				editor.select(index)
			}
			return true
		}
	}
	if layout.inspector.contains(x, y) && x > layout.inspector.x {
		if y == layout.inspector.y {
			editor.switch_tab(x > layout.inspector.x + left_tab_width)
			return true
		}
		fields := editor.inspector_fields()
		index := editor.inspector_start(layout.inspector.h - 1, fields.len) + y - layout.inspector.y - 1
		if index < fields.len {
			editor.run_action(fields[index], mut app)
			return true
		}
	}
	return false
}

fn editor_canvas_key(mut canvas vtk.Ctl, event vtk.Event, mut app vtk.App) bool {
	// VTK offers Ctrl+C to the focused canvas before handling text copy.
	return event.kind == .key && event.ctrl && event.key in [int(`c`), int(`C`)]
		&& editor_key(mut canvas, event, mut app)
}

fn editor_key(mut window vtk.Ctl, event vtk.Event, mut app vtk.App) bool {
	mut editor := window.context[Editor]() or { return false }
	key := if event.key >= `A` && event.key <= `Z` { event.key + 32 } else { event.key }
	if event.alt {
		return false
	}
	if event.ctrl {
		action := match key {
			`n` { Action.new_scene }
			`o` { Action.open_scene }
			`s` {
				if event.shift { Action.save_as } else { Action.save_scene }
			}
			`e` { Action.export_geometry }
			`g` { Action.group_objects }
			`u` { Action.ungroup_objects }
			`q` { Action.quit }
			`z` {
				if event.shift { Action.redo } else { Action.undo }
			}
			`y` { Action.redo }
			`x` { Action.cut }
			`c` { Action.copy }
			`v` { Action.paste }
			else { return false }
		}
		editor.run_action(action, mut app)
		return true
	}
	editor.drag = Drag{}
	match key {
		`q` { editor.tool = .select }
		`w` { editor.tool = .move }
		`e` { editor.tool = .rotate }
		`r` { editor.tool = .scale }
		`x`, `y`, `z` {
			if editor.tool != .scale { return false }
			axis := match key {
				`x` { ScaleAxis.x }
				`y` { ScaleAxis.y }
				else { ScaleAxis.z }
			}
			editor.scale_axis = if editor.scale_axis == axis { .all } else { axis }
		}
		`1` { editor.run_action(.add_cube, mut app) }
		`2` { editor.run_action(.add_sphere, mut app) }
		`3` { editor.run_action(.add_light, mut app) }
		`4` { editor.run_action(.object_mode, mut app) }
		`5` { editor.run_action(.triangle_mode, mut app) }
		`6` { editor.run_action(.edge_mode, mut app) }
		`7` { editor.run_action(.vertex_mode, mut app) }
		`t` { editor.run_action(.extrude, mut app) }
		`f` { editor.run_action(.frame_selection, mut app) }
		`p` { editor.run_action(.render_panel, mut app) }
		`g` { editor.run_action(.grid, mut app) }
		int(vtk.Key.home) { editor.run_action(.reset_view, mut app) }
		int(vtk.Key.delete), int(vtk.Key.backspace) {
			if editor.component_mode == .object { editor.run_action(.delete_object, mut app) }
		}
		int(vtk.Key.left) { editor.turn_view(-0.15, 0) }
		int(vtk.Key.right) { editor.turn_view(0.15, 0) }
		int(vtk.Key.up) { editor.turn_view(0, 0.12) }
		int(vtk.Key.down) { editor.turn_view(0, -0.12) }
		`+`, `=` { editor.zoom(-1) }
		`-` { editor.zoom(1) }
		`[`, `]` {
			count := editor.project.entities.len
			if count > 0 {
				step := if key == `[` { -1 } else { 1 }
				index := if editor.selected < 0 && step < 0 {
					count - 1
				} else {
					(editor.selected + step + count) % count
				}
				editor.select(index)
			}
		}
		else { return false }
	}
	editor.redraw(false)
	return true
}
