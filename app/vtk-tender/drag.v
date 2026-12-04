module main

import math
import v3d

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

enum DragMode {
	orbit
	pan
	move
	rotate
	scale
	component
}

struct Drag {
mut:
	active     bool
	moved      bool
	recorded   bool
	deselect   bool
	mode       DragMode
	x          int
	y          int
	world_unit f32
}

fn (mut e Editor) begin_drag(rect vtk.Rect, event vtk.Event) {
	width := e.project.render.display.pixel_width()
	height := width * 2
	e.render_view(rect.w * width, rect.h * height) or { return }
	mut hit := v3d.PixelHit{}
	x, y := (event.x - rect.x) * width, (event.y - rect.y) * height
	mut hit_x, mut hit_y := x, y
	for row in y .. y + height {
		for column in x .. x + width {
			if pixel := e.frame.pick(column, row) {
				if pixel.object_id != 0 && (hit.object_id == 0 || pixel.depth < hit.depth) {
					hit = pixel
					hit_x, hit_y = column, row
				}
			}
		}
	}
	if event.ctrl && !event.alt && !event.shift {
		e.toggle_selected(e.project.entity_index(hit.object_id))
		return
	}
	mut mode := DragMode.orbit
	if event.shift {
		mode = .pan
	} else if !event.alt && hit.object_id != 0 {
		mut index := e.project.entity_index(hit.object_id)
		if index >= 0 {
			if e.component_mode == .object && e.selected >= 0 {
				active := e.project.entities[e.selected]
				if active.kind == .group && e.project.parents(e.project.entities[index]).any(it.id == active.id) {
					index = e.selected
				}
			}
			item := e.project.entities[index]
			e.select(index)
			if e.component_mode != .object && item.kind.is_mesh() {
				e.pick_component(index, hit_x, hit_y)
				if e.tool == .move && e.component.triangle >= 0 { mode = .component }
			} else {
				transformable := item.kind.is_mesh() || item.kind == .group
				mode = match e.tool {
					.select { .orbit }
					.move { .move }
					.rotate {
						if transformable { DragMode.rotate } else { DragMode.orbit }
					}
					.scale {
						if transformable { DragMode.scale } else { DragMode.orbit }
					}
				}
			}
		}
	}
	depth := if mode in [.move, .component] { hit.depth } else { e.project.orbit.distance }
	e.drag = Drag{
		active:     true
		deselect:   !event.alt && !event.shift && hit.object_id == 0
		mode:       mode
		x:          event.x
		y:          event.y
		world_unit: depth * math.tanf(view_fov / (2 * degrees)) / rect.h
	}
}

fn (mut e Editor) update_drag(x int, y int) {
	dx, dy := f32(x - e.drag.x), f32(y - e.drag.y)
	if dx == 0 && dy == 0 {
		return
	}
	e.drag.x, e.drag.y = x, y
	e.drag.moved = true
	if e.drag.mode == .orbit {
		e.turn_view(-dx * 0.045, dy * 0.072)
		return
	}
	camera := e.project.orbit.camera()
	delta := camera.local_delta(v3d.vec3(dx, -dy * 2, 0)).scale(e.drag.world_unit)
	if e.drag.mode == .pan {
		e.project.orbit.target = e.project.orbit.target - delta
		e.redraw(true)
		return
	}
	if e.selected < 0 {
		return
	}
	if e.drag.mode == .component {
		e.move_component(delta)
		return
	}
	mut t := e.project.entities[e.selected].transform
	match e.drag.mode {
		.move {
			local := e.project.parent_space_delta(e.project.entities[e.selected], delta) or { return }
			t.position = t.position + local
		}
		.rotate { t.rotation = t.rotation + v3d.vec3(dy * 0.11, dx * 0.075, 0) }
		.scale {
			factor := f32(math.exp((dx - dy * 2) * 0.045))
			before := t.scale_xyz.scale(t.scale)
			t.scale_xyz = v3d.vec3(if e.scale_axis in [.all, .x] {
				clamp_scale(before.x * factor)
			} else {
				before.x
			},
				if e.scale_axis in [.all, .y] { clamp_scale(before.y * factor) } else { before.y },
				if e.scale_axis in [.all, .z] { clamp_scale(before.z * factor) } else { before.z })
			t.scale = 1
		}
		else {}
	}
	item := e.project.entities[e.selected]
	if t == item.transform { return }
	e.record_drag_edit('${e.drag.mode.str().capitalize()} ${item.name}')
	e.project.entities[e.selected].transform = t
	e.changed()
}

fn (mut e Editor) record_drag_edit(label string) {
	if !e.drag.recorded {
		e.record_edit(label)
		e.drag.recorded = true
	}
}

fn clamp_scale(value f32) f32 {
	return math.clamp(value, f32(0.05), f32(1000))
}

fn (mut e Editor) turn_view(yaw f32, pitch f32) {
	e.project.orbit.yaw = f32(math.fmod(e.project.orbit.yaw + yaw, 2 * math.pi))
	e.project.orbit.pitch = math.clamp(e.project.orbit.pitch + pitch, -orbit_pitch_limit, orbit_pitch_limit)
	e.redraw(true)
}

fn (mut e Editor) zoom(steps int) {
	e.project.orbit.distance = math.clamp(e.project.orbit.distance * f32(math.pow(1.15, steps)), 0.3, 20000)
	e.redraw(true)
}
