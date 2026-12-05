module main

import app.vtkcolor
import math
import v3d
import v3d.stiv

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

const selection_color = vtk.color_rgb(255, 164, 83)
const display_labels = ['Color blocks', 'Mono blocks', 'Braille color', 'Braille foreground',
	'Braille monochrome', 'ASCII foreground', 'ASCII monochrome', 'ASCII background']
const color_depth_labels = ['Truecolor', '256 colors']

enum DisplayMode {
	blocks
	mono_blocks
	braille
	braille_foreground
	braille_mono
	ascii_color
	ascii_mono
	ascii_background
}

fn (mode DisplayMode) pixel_width() int {
	return mode.stiv_mode().cell_width()
}

fn (mode DisplayMode) stiv_mode() stiv.Mode {
	return match mode {
		.blocks { .blocks }
		.mono_blocks { .blocks_gray }
		.braille { .braille }
		.braille_foreground { .braille_foreground }
		.braille_mono { .braille_mono }
		.ascii_color { .ascii_color }
		.ascii_mono { .ascii }
		.ascii_background { .ascii_background }
	}
}

fn (mut e Editor) paint_view(mut screen vtk.Screen, rect vtk.Rect) {
	if rect.w < 1 || rect.h < 1 { return }
	settings := e.project.render
	mode := settings.display.stiv_mode()
	scale := mode.cell_width()
	e.render_view(rect.w * scale, rect.h * scale * 2) or {
		screen.text(rect.x + 1, rect.y, err.msg(), vtk.bright_white, vtk.black, 0)
		return
	}
	clip := screen.set_clip(rect)
	defer { screen.restore_clip(clip) }
	rgb := e.highlighted_raster()
	cell_mode := if screen.ascii { mode.ascii_fallback() } else { mode }
	cells := if scale == cell_mode.cell_width() {
		stiv.raster_cells(rgb, e.frame.width, e.frame.height, cell_mode) or { return }
	} else {
		stiv.raster_cells_scaled(rgb, e.frame.width, e.frame.height, rect.w, rect.h * 2,
			cell_mode) or { return }
	}
	for i, cell in cells {
		fg := if color := cell.fg {
			vtkcolor.encode(color, settings.color_depth)
		} else {
			vtk.bright_white
		}
		bg := if color := cell.bg {
			vtkcolor.encode(color, settings.color_depth)
		} else {
			vtk.black
		}
		screen.put(rect.x + i % rect.w, rect.y + i / rect.w, cell.glyph, fg, bg, 0)
	}
	if rect.w >= 16 {
		lighting := if e.project.render.unlit { ' / Unlit' } else { '' }
		component := if e.component_mode == .object { '' } else { ' / ${e.component_mode.label()}' }
		screen.text(rect.x + 1, rect.y, ' Perspective${lighting}${component} ', soft_text, base_bg, 0)
	}
}

struct ComponentMarker {
	a  v3d.Projection
	b  v3d.Projection
	id u32
}

fn (e &Editor) component_marker() ?ComponentMarker {
	if e.component_mode !in [.edge, .vertex] { return none }
	t := e.picked_triangle() or { return none }
	item := e.project.entities[e.selected]
	corners := triangle_corners(t)
	a := e.frame.project(e.project.world_point(item, corners[e.component.corner].position))?
	b := if e.component_mode == .edge {
		next := corners[(e.component.corner + 1) % 3]
		e.frame.project(e.project.world_point(item, next.position))?
	} else {
		a
	}
	return ComponentMarker{a, b, item.id}
}

fn (e &Editor) highlighted_raster() []u8 {
	selected := e.selection_tree()
	if selected.len == 0 { return e.frame.rgb() }
	mut rgb := e.frame.rgb().clone()
	marker := e.component_marker() or { ComponentMarker{} }
	active := if e.selected >= 0 { e.project.entities[e.selected].id } else { u32(0) }
	for y in 0 .. e.frame.height {
		for x in 0 .. e.frame.width {
			id := e.pick_id(x, y)
			i := (y * e.frame.width + x) * 3
			face := e.component_mode == .triangle && e.component.triangle >= 0 && id == active
				&& (e.frame.triangle_at(x, y) or { -1 }) == e.component.triangle
			mark := marker.id != 0 && (id == marker.id || id == 0)
				&& projected_distance(f32(x) + 0.5, f32(y) + 0.5, marker.a, marker.b) < math.max(f32(2), f32(e.frame.width) / 80)
			if face || mark {
				rgb[i], rgb[i + 1], rgb[i + 2] = 77, 228, 205
			} else if id in selected && (e.pick_id(x - 1, y) != id || e.pick_id(x + 1, y) != id
				|| e.pick_id(x, y - 1) != id || e.pick_id(x, y + 1) != id) {
				rgb[i], rgb[i + 1], rgb[i + 2] = 255, 164, 83
			}
		}
	}
	return rgb
}
