module main

import math

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

const base_bg = vtk.color_rgb(28, 32, 40)
const panel_bg = vtk.color_rgb(34, 39, 49)
const field_bg = vtk.color_rgb(40, 46, 58)
const separator_color = vtk.color_rgb(78, 89, 107)
const soft_text = vtk.color_rgb(175, 187, 205)
const text_color = vtk.color_rgb(227, 233, 241)
const selected_bg = vtk.color_rgb(81, 52, 39)
const mode_bg = vtk.color_rgb(44, 66, 94)
const mode_text = vtk.color_rgb(171, 210, 252)
const tool_labels = ['Q Select', 'W Move', 'E Rotate', 'R Scale']!
const add_buttons = [Command{.add_cube, '+ Cube', ''}, Command{.add_sphere, '+ Sphere', ''},
	Command{.add_light, '+ Light', ''}]!
const left_tab_width = 13

struct EditorLayout {
	toolbar   vtk.Rect
	viewport  vtk.Rect
	outliner  vtk.Rect
	inspector vtk.Rect
	footer    vtk.Rect
}

fn editor_layout(area vtk.Rect) EditorLayout {
	height := math.max(0, area.h - 2)
	side := if area.w >= 48 && height >= 5 { vtk.clamp(area.w / 3, 21, 33) } else { 0 }
	view_width := area.w - side
	top := area.y + 1
	x := area.x + view_width
	list_height := if side > 0 { vtk.clamp(height / 3, 2, 9) } else { 0 }
	return EditorLayout{
		toolbar:   vtk.Rect{area.x, area.y, area.w, math.min(1, area.h)}
		viewport:  vtk.Rect{area.x, top, view_width, height}
		outliner:  vtk.Rect{x, top, side, list_height}
		inspector: vtk.Rect{x, top + list_height, side, height - list_height}
		footer:    vtk.Rect{area.x, area.y + area.h - 1, area.w, int(area.h > 1)}
	}
}

fn (layout EditorLayout) outliner_rows() int {
	return math.max(0, layout.outliner.h - 1)
}

struct ShelfButton {
	label  string
	area   vtk.Rect
	tool   ?Tool
	action ?Action
}

fn shelf_buttons(area vtk.Rect) []ShelfButton {
	mut buttons := []ShelfButton{cap: 7}
	mut x := area.x + 1
	for i, label in tool_labels {
		w := label.len + 2
		buttons << ShelfButton{ label: label, area: vtk.Rect{x, area.y, w, area.h}, tool: Tool.from(i) or { continue } }
		x += w + 1
	}
	if area.w >= 72 {
		x = area.x + area.w - 31
		for cmd in add_buttons {
			w := cmd.label.len + 2
			buttons << ShelfButton{ label: cmd.label, area: vtk.Rect{x, area.y, w, area.h}, action: cmd.action }
			x += w + 1
		}
	}
	return buttons
}

fn (mut editor Editor) paint(area vtk.Rect, mut screen vtk.Screen) {
	layout := editor_layout(area)
	editor.paint_view(mut screen, layout.viewport)
	editor.paint_shelf(mut screen, layout.toolbar)
	if layout.outliner.w > 0 {
		editor.paint_outliner(mut screen, layout.outliner)
		editor.paint_inspector(mut screen, layout.inspector)
	}
	if layout.footer.h == 0 {
		return
	}
	row := layout.footer
	screen.fill(row, ` `, soft_text, base_bg)
	hint := match editor.tool {
		.select { 'Drag orbit' }
		.move { 'Drag ${editor.component_mode.label().to_lower()} to move' }
		.rotate { 'Drag object to rotate' }
		.scale { 'Drag scale (${editor.scale_axis})   X/Y/Z axis' }
	}
	screen.text(row.x + 1, row.y, '${hint}   Shift+drag pan   Wheel zoom   F frame', soft_text, base_bg, 0)
}

fn (e &Editor) paint_shelf(mut screen vtk.Screen, area vtk.Rect) {
	clip := screen.set_clip(area)
	defer { screen.restore_clip(clip) }
	screen.fill(area, ` `, text_color, base_bg)
	for button in shelf_buttons(area) {
		active := if tool := button.tool { e.tool == tool } else { false }
		fg, bg := if active { mode_text, mode_bg } else { soft_text, panel_bg }
		screen.fill(button.area, ` `, fg, bg)
		screen.text(button.area.x + 1, area.y, button.label, fg, bg, if active {
			vtk.bold
		} else {
			0
		})
	}
}

fn (e &Editor) outliner_start(rows int) int {
	return vtk.clamp(e.outliner_top, 0, e.project.entities.len - rows)
}

fn (e &Editor) paint_outliner(mut screen vtk.Screen, area vtk.Rect) {
	clip := screen.set_clip(area)
	defer { screen.restore_clip(clip) }
	screen.fill(area, ` `, text_color, panel_bg)
	screen.fill(vtk.Rect{area.x, area.y, 1, area.h}, `│`, separator_color, base_bg)
	screen.text(area.x + 2, area.y, 'OUTLINER', soft_text, panel_bg, vtk.bold)
	count := e.project.entities.len.str()
	screen.text(area.x + area.w - count.len - 1, area.y, count, soft_text, panel_bg, 0)
	rows := area.h - 1
	start := e.outliner_start(rows)
	ordered := e.project.outliner_rows()
	if start > 0 { screen.put(area.x, area.y + 1, `^`, mode_text, base_bg, 0) }
	if start + rows < ordered.len {
		screen.put(area.x, area.y + area.h - 1, `v`, mode_text, base_bg, 0)
	}
	for i in 0 .. rows {
		y := area.y + i + 1
		if start + i >= ordered.len {
			break
		}
		row := ordered[start + i]
		index := row.index
		item := e.project.entities[index]
		icon := match item.kind {
			.cube { `□` }
			.sphere { `○` }
			.light { `*` }
			.prism, .pyramid { `^` }
			.torus { `@` }
			.plane { `_` }
			.fog_point { `~` }
			.group { `+` }
			.mesh { `#` }
		}
		active := index == e.selected || item.id in e.multi
		bg := if active { selected_bg } else { panel_bg }
		fg := if active {
			selection_color
		} else if e.project.visible(item) {
			text_color
		} else {
			separator_color
		}
		screen.fill(vtk.Rect{area.x + 1, y, area.w - 1, 1}, ` `, fg, bg)
		indent := math.min(2 * row.depth, area.w - 8)
		screen.put(area.x + 2 + indent, y, if screen.ascii && item.kind == .sphere {
			`o`
		} else {
			icon
		}, fg, bg, 0)
		name := if item.hidden { '${item.name} (hidden)' } else { item.name }
		screen.text(area.x + 4 + indent, y, name, fg, bg, 0)
	}
}
