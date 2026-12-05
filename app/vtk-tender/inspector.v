module main

import math
import v3d

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

fn (e &Editor) inspector_fields() []Action {
	if e.render_tab {
		return render_fields
	}
	if e.selected < 0 {
		return []Action{}
	}
	return e.project.entities[e.selected].kind.fields()
}

fn (e &Editor) inspector_start(rows int, count int) int {
	return vtk.clamp(e.inspector_top, 0, count - rows)
}

fn (e &Editor) paint_inspector(mut screen vtk.Screen, area vtk.Rect) {
	clip := screen.set_clip(area)
	defer { screen.restore_clip(clip) }
	screen.fill(area, ` `, text_color, panel_bg)
	screen.fill(vtk.Rect{area.x, area.y, 1, area.h}, `│`, separator_color, base_bg)
	for i, label in ['Properties', 'Render'] {
		x := area.x + 1 + i * left_tab_width
		active := (i == 1) == e.render_tab
		fg, bg := if active { mode_text, mode_bg } else { soft_text, base_bg }
		width := if i == 0 { left_tab_width } else { area.w - left_tab_width - 1 }
		screen.fill(vtk.Rect{x, area.y, width, 1}, ` `, fg, bg)
		screen.text(x + 1, area.y, label, fg, bg, if active { vtk.bold } else { 0 })
	}
	fields := e.inspector_fields()
	if fields.len == 0 {
		screen.text(area.x + 2, area.y + 2, 'Select an object', soft_text, panel_bg, 0)
		return
	}
	rows := area.h - 1
	start := e.inspector_start(rows, fields.len)
	if start > 0 {
		screen.put(area.x, area.y + 1, `^`, mode_text, base_bg, 0)
	}
	if start + rows < fields.len {
		screen.put(area.x, area.y + area.h - 1, `v`, mode_text, base_bg, 0)
	}
	for i in 0 .. math.min(rows, fields.len - start) {
		field := fields[start + i]
		y := area.y + i + 1
		value, swatch := e.field_value(field)
		label := field.field_label()
		screen.text(area.x + 2, y, label, soft_text, panel_bg, 0)
		w := area.w - 4 - label.len
		x := area.x + area.w - 1 - w
		screen.fill(vtk.Rect{x, y, w, 1}, ` `, text_color, field_bg)
		if swatch >= 0 {
			color := 0x1000000 | swatch
			screen.fill(vtk.Rect{x, y, math.min(w, 2), 1}, ` `, color, color)
		}
		screen.text(x + if swatch >= 0 { 3 } else { 1 }, y, value, text_color, field_bg, 0)
	}
}

fn (e &Editor) field_value(action Action) (string, int) {
	if e.render_tab {
		settings := e.project.render
		value := match action {
			.shading {
				if settings.unlit { 'Unlit' } else { 'Lit' }
			}
			.ambient { '${settings.ambient:.2f}' }
			.background { '#${settings.background:06X}' }
			.exposure { '${settings.exposure:.2f}' }
			.bloom { '${settings.bloom:.2f}' }
			.filtering {
				if settings.linear { 'Linear' } else { 'Nearest' }
			}
			.grid {
				if settings.grid { 'On' } else { 'Off' }
			}
			.light_guides {
				if settings.light_guides { 'On' } else { 'Off' }
			}
			.shadows {
				if settings.shadows { 'On' } else { 'Off' }
			}
			.fog {
				if settings.fog { 'On' } else { 'Off' }
			}
			.display { display_labels[int(settings.display)] }
			.color_depth { color_depth_labels[int(settings.color_depth)] }
			else { '' }
		}
		return value, if action == .background { settings.background } else { -1 }
	}
	item := e.project.entities[e.selected]
	value := match action {
		.rename { item.name }
		.location { vector_label(item.transform.position) }
		.rotation { vector_label(item.transform.rotation.scale(degrees)) }
		.scale { vector_label(item.transform.scale_xyz.scale(item.transform.scale)) }
		.color { '#${item.rgb:06X}' }
		.texture { item.texture_label() }
		.intensity { '${item.intensity:.2f}' }
		.light_range { '${item.light_range:.2f}' }
		.fog_radius { '${item.fog_radius:.2f}' }
		.fog_density { '${item.fog_density:.2f}' }
		.visibility {
			if item.hidden {
				'Off'
			} else if !e.project.visible(item) {
				'Group off'
			} else {
				'On'
			}
		}
		else { '' }
	}
	return value, if action == .color { item.rgb } else { -1 }
}

fn vector_label(v v3d.Vec3) string {
	return '${v.x:.1f} ${v.y:.1f} ${v.z:.1f}'
}
