module main

import math
import os
import v3d

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

const degrees = f32(180 / math.pi)

enum Action {
	new_scene
	open_scene
	save_scene
	save_as
	export_geometry
	import_object
	export_object
	export_obj
	quit
	undo
	redo
	history
	cut
	copy
	paste
	add_cube
	add_sphere
	add_light
	add_plane
	add_prism
	add_pyramid
	add_torus
	add_fog
	delete_object
	rename
	location
	rotation
	scale
	color
	texture
	intensity
	light_range
	fog_radius
	fog_density
	visibility
	group_objects
	ungroup_objects
	object_mode
	triangle_mode
	edge_mode
	vertex_mode
	extrude
	union
	difference
	intersection
	frame_selection
	reset_view
	render_panel
	shading
	ambient
	background
	exposure
	bloom
	filtering
	grid
	light_guides
	shadows
	fog
	display
	color_depth
	about
}

struct Command {
	action Action
	label  string
	key    string
}

const render_fields = [Action.shading, .shadows, .fog, .display, .color_depth, .ambient,
	.background, .exposure, .bloom, .filtering, .grid, .light_guides]

fn (mut e Editor) make_menus(mut window vtk.Ctl) {
	mut file := window.add_menu('File')
	e.add_commands(mut file, [Command{.new_scene, 'New', 'Ctrl+N'},
		Command{.open_scene, 'Open…', 'Ctrl+O'}, Command{.save_scene, 'Save', 'Ctrl+S'},
		Command{.save_as, 'Save As…', 'Ctrl+Shift+S'},
		Command{.export_geometry, 'Export Geometry CSV…', 'Ctrl+E'},
		Command{.import_object, 'Import Object…', ''},
		Command{.export_object, 'Export Object Bundle…', ''},
		Command{.export_obj, 'Export Wavefront OBJ…', ''}, Command{.quit, 'Quit', 'Ctrl+Q'}])
	mut edit := window.add_menu('Edit')
	e.add_commands(mut edit, [Command{.undo, 'Undo', 'Ctrl+Z'}, Command{.redo, 'Redo', 'Ctrl+Y'},
		Command{.history, 'History…', ''}])
	edit.menu_separator()
	e.add_commands(mut edit, [Command{.cut, 'Cut', 'Ctrl+X'}, Command{.copy, 'Copy', 'Ctrl+C'},
		Command{.paste, 'Paste', 'Ctrl+V'}])
	mut add := window.add_menu('Add')
	e.add_commands(mut add, [Command{.add_cube, 'Cube', '1'}, Command{.add_sphere, 'Sphere', '2'},
		Command{.add_prism, 'N-sided Prism…', ''}, Command{.add_pyramid, 'Pyramid…', ''},
		Command{.add_torus, 'Torus', ''}, Command{.add_plane, 'Plane', ''},
		Command{.add_light, 'Point Light', '3'}, Command{.add_fog, 'Fog Point', ''}])
	mut object := window.add_menu('Object')
	for field in [Action.rename, .location, .rotation, .scale, .color, .texture, .intensity,
		.light_range, .fog_radius, .fog_density, .visibility] {
		e.add_commands(mut object, [Command{field, field.field_label() + '…', ''}])
	}
	object.menu_separator()
	e.add_commands(mut object, [Command{.group_objects, 'Group Selection', 'Ctrl+G'},
		Command{.ungroup_objects, 'Ungroup', 'Ctrl+U'}, Command{.delete_object, 'Delete', 'Del'}])
	mut mesh := window.add_menu('Mesh')
	e.add_commands(mut mesh, [Command{.object_mode, 'Object Selection', '4'},
		Command{.triangle_mode, 'Triangle Selection', '5'}, Command{.edge_mode, 'Edge Selection', '6'},
		Command{.vertex_mode, 'Vertex Selection', '7'}, Command{.extrude, 'Extrude Triangle…', 'T'}])
	mesh.menu_separator()
	e.add_commands(mut mesh, [Command{.union, 'Boolean Union', ''},
		Command{.difference, 'Boolean Difference (A − B)', ''},
		Command{.intersection, 'Boolean Intersection', ''}])
	mut view := window.add_menu('View')
	e.add_commands(mut view, [Command{.frame_selection, 'Frame Selection', 'F'},
		Command{.reset_view, 'Reset View', 'Home'},
		Command{.render_panel, 'Switch Properties / Render', 'P'}])
	mut render := window.add_menu('Render')
	for field in render_fields {
		e.add_commands(mut render, [Command{field, field.field_label(), ''}])
	}
	mut help := window.add_menu('Help')
	e.add_commands(mut help, [Command{.about, 'About', ''}])
}

fn (mut e Editor) add_commands(mut menu vtk.Ctl, commands []Command) {
	for command in commands {
		action := command.action
		menu.menu_item(command.label, fn [mut e, action] (mut _ vtk.Ctl, mut app vtk.App) {
			e.run_action(action, mut app)
		}, shortcut: command.key)
	}
}

fn (mut e Editor) run_action(action Action, mut app vtk.App) {
	e.drag = Drag{}
	match action {
		.undo, .redo {
			if !e.step_history(action == .redo) {
				app.notify('Nothing to ${action}', 1500)
			}
		}
		.history { e.show_history(mut app) }
		.cut, .copy, .paste { e.clipboard_action(action, mut app) }
		.new_scene {
			if e.confirm_replacement(mut app) {
				e.set_project(new_project(false), map[u32]v3d.Texture{}, '')
				e.refresh_title()
			}
		}
		.open_scene {
			if path := app.file_pick_for(e.window, e.directory()) {
				if e.confirm_replacement(mut app) {
					project, textures := load_project(path) or {
						app.msgbox_for(e.window, 'Open Scene', err.msg())
						return
					}
					e.set_project(project, textures, os.abs_path(path))
					e.refresh_title()
				}
			}
		}
		.save_scene, .save_as { e.save(mut app, action == .save_as) }
		.export_geometry {
			name := if e.path == '' {
				'scene.csv'
			} else {
				os.file_name(e.path).trim_string_right(os.file_ext(e.path)) + '.csv'
			}
			path := e.choose_destination(mut app, 'Export Geometry CSV', os.join_path(e.directory(), name), '.csv') or { return }
			export_csv(path, &e.project) or {
				app.msgbox_for(e.window, 'Export Geometry CSV', err.msg())
				return
			}
			app.notify('Exported ${os.file_name(path)}', 2000)
		}
		.quit { app.close(mut e.window) }
		.about { app.about_app_for(e.window, app_info) }
		.import_object, .export_object, .export_obj { e.object_file(action, mut app) }
		.add_cube { e.add(.cube) }
		.add_sphere { e.add(.sphere) }
		.add_light { e.add(.light) }
		.add_fog { e.add(.fog_point) }
		.add_plane { e.add(.plane) }
		.add_torus { e.add(.torus) }
		.add_prism, .add_pyramid {
			kind := if action == .add_prism { Primitive.prism } else { Primitive.pyramid }
			count := ask_number(mut app, e.window, '${kind.label()} Base Sides', if kind == .prism {
				f32(6)
			} else {
				f32(4)
			}, 3, 64) or { return }
			if count != int(count) {
				app.notify('Enter a whole number of sides', 2200)
				return
			}
			e.add_shape(kind, int(count))
		}
		.delete_object { e.delete_selected('Delete Objects') }
		.group_objects { e.group_selection() or { app.notify(err.msg(), 3200) } }
		.ungroup_objects { e.ungroup_selection() or { app.notify(err.msg(), 3200) } }
		.object_mode { e.set_component_mode(.object) }
		.triangle_mode { e.set_component_mode(.triangle) }
		.edge_mode { e.set_component_mode(.edge) }
		.vertex_mode { e.set_component_mode(.vertex) }
		.extrude {
			if e.component_mode != .triangle || e.component.triangle < 0 {
				app.notify('Select a triangle to extrude', 2600)
				return
			}
			distance := ask_number(mut app, e.window, 'Extrude Along Local Normal', 0.4, -1000, 1000) or { return }
			e.extrude_triangle(distance) or { app.notify(err.msg(), 3200) }
		}
		.union, .difference, .intersection {
			op := match action {
				.union { BooleanOp.union }
				.difference { BooleanOp.difference }
				else { BooleanOp.intersection }
			}
			e.boolean_selection(op) or { app.notify(err.msg(), 3800) }
		}
		.frame_selection, .reset_view {
			if action == .frame_selection && e.selected >= 0 {
				item := e.project.entities[e.selected]
				e.project.orbit.target = e.project.world_position(item)
				mut radius := f32(1)
				for id, _ in e.selection_tree() {
					member := e.project.entities[e.project.entity_index(id)]
					if box := e.project.world_mesh(member).bounds() {
						center := (box.min + box.max).scale(0.5)
						radius = math.max(radius, (center - e.project.orbit.target).length() + (box.max - center).length())
					} else if member.kind == .fog_point {
						radius = math.max(radius, member.fog_radius)
					}
				}
				e.project.orbit.distance = math.clamp(radius * 3, f32(0.3), f32(20000))
			} else {
				e.project.orbit = default_orbit
			}
			e.redraw(true)
		}
		.render_panel { e.switch_tab(!e.render_tab) }
		.shading, .ambient, .background, .exposure, .bloom, .filtering, .grid, .light_guides,
		.shadows, .fog, .display, .color_depth {
			e.edit_render(action, mut app)
		}
		else { e.edit_entity(action, mut app) }
	}
	e.redraw(false)
}

fn (mut e Editor) switch_tab(render bool) {
	if e.render_tab != render {
		e.render_tab = render
		e.inspector_top = 0
		e.redraw(false)
	}
}
