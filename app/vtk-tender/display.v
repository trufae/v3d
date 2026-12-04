module main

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
	'Braille monochrome', 'ASCII color', 'ASCII monochrome']

enum DisplayMode {
	blocks
	mono_blocks
	braille
	braille_foreground
	braille_mono
	ascii_color
	ascii_mono
}

fn (mode DisplayMode) pixel_width() int {
	return if mode in [.braille, .braille_foreground, .braille_mono] { 2 } else { 1 }
}

fn (mode DisplayMode) stiv_mode() stiv.Mode {
	return match mode {
		.braille { .braille }
		.braille_foreground { .braille_foreground }
		.braille_mono { .braille_mono }
		.ascii_color { .ascii_color }
		else { .ascii }
	}
}

fn (mut e Editor) paint_view(mut screen vtk.Screen, rect vtk.Rect) {
	if rect.w < 1 || rect.h < 1 { return }
	mode := e.project.render.display
	scale := mode.pixel_width()
	e.render_view(rect.w * scale, rect.h * scale * 2) or {
		screen.text(rect.x + 1, rect.y, err.msg(), vtk.bright_white, vtk.black, 0)
		return
	}
	clip := screen.set_clip(rect)
	defer { screen.restore_clip(clip) }
	rgb := e.highlighted_raster()
	if mode in [.blocks, .mono_blocks] && !screen.ascii {
		for y in 0 .. rect.h {
			for x in 0 .. rect.w {
				i := (y * 2 * rect.w + x) * 3
				top := block_color(rgb, i, mode == .mono_blocks)
				bottom := block_color(rgb, i + rect.w * 3, mode == .mono_blocks)
				screen.put(rect.x + x, rect.y + y, if top == bottom { ` ` } else { `▀` }, top, bottom, 0)
			}
		}
	} else {
		// ASCII-only terminal profiles use one cell per 1×2 output sample.
		cell_mode := if screen.ascii { stiv.Mode.ascii } else { mode.stiv_mode() }
		pixels := if screen.ascii && scale > 1 { shrink_to_ascii(rgb, rect.w, rect.h) } else { rgb }
		width := if screen.ascii { rect.w } else { e.frame.width }
		height := if screen.ascii { rect.h * 2 } else { e.frame.height }
		cells := stiv.raster_cells(pixels, width, height, cell_mode) or { return }
		for i, cell in cells {
			fg := if color := cell.fg { 0x1000000 | int(color) } else { text_color }
			bg := if color := cell.bg { 0x1000000 | int(color) } else { vtk.black }
			screen.put(rect.x + i % rect.w, rect.y + i / rect.w, cell.glyph, fg, bg, 0)
		}
	}
	if rect.w >= 16 {
		lighting := if e.project.render.unlit { ' / Unlit' } else { '' }
		component := if e.component_mode == .object { '' } else { ' / ${e.component_mode.label()}' }
		screen.text(rect.x + 1, rect.y, ' Perspective${lighting}${component} ', soft_text, base_bg, 0)
	}
}

fn block_color(rgb []u8, i int, mono bool) int {
	r, g, b := int(rgb[i]), int(rgb[i + 1]), int(rgb[i + 2])
	if mono {
		gray := (3 * r + 6 * g + b) / 10
		return vtk.color_rgb(gray, gray, gray)
	}
	return vtk.color_rgb(r, g, b)
}

fn shrink_to_ascii(rgb []u8, width int, height int) []u8 {
	mut output := []u8{len: width * height * 6}
	for y in 0 .. height * 2 {
		for x in 0 .. width {
			at := (y * 4 * width + x * 2) * 3
			out := (y * width + x) * 3
			for i in 0 .. 3 { output[out + i] = rgb[at + i] }
		}
	}
	return output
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
