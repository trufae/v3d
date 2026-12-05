module main

import encoding.base64
import math
import os
import strconv
import v3d
import v3d.stiv

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

const mesh_fields = [Action.rename, .location, .rotation, .scale, .color, .texture, .visibility]
const light_fields = [Action.rename, .location, .color, .intensity, .light_range, .visibility]
const fog_fields = [Action.rename, .location, .color, .fog_radius, .fog_density, .visibility]
const group_fields = [Action.rename, .location, .rotation, .scale, .visibility]

fn (kind Primitive) fields() []Action {
	return match kind {
		.light { light_fields }
		.fog_point { fog_fields }
		.group { group_fields }
		else { mesh_fields }
	}
}

fn (action Action) field_label() string {
	return match action {
		.rename { 'Name' }
		.location { 'Location' }
		.rotation { 'Rotation' }
		.scale { 'Scale XYZ' }
		.color { 'Color' }
		.texture { 'Texture' }
		.intensity { 'Intensity' }
		.light_range { 'Range' }
		.fog_radius { 'Radius' }
		.fog_density { 'Density' }
		.visibility { 'Visible' }
		.shading { 'Shading' }
		.ambient { 'Ambient' }
		.background { 'Background' }
		.exposure { 'Exposure' }
		.bloom { 'Bloom' }
		.filtering { 'Filtering' }
		.grid { 'Grid' }
		.light_guides { 'Light/fog guides' }
		.shadows { 'Shadows' }
		.fog { 'Fog volumes' }
		.display { 'Display' }
		.color_depth { 'Color depth' }
		else { '' }
	}
}

fn (mut e Editor) edit_entity(action Action, mut app vtk.App) {
	if e.selected < 0 {
		app.notify('Select an object first', 1600)
		return
	}
	original := e.project.entities[e.selected]
	mut item := original
	mut texture := v3d.Texture{}
	if action !in item.kind.fields() {
		app.notify('${action.field_label()} is unavailable for ${item.kind.label()}', 1600)
		return
	}
	owner := e.window
	match action {
		.rename {
			name := app.prompt_for(owner, 'Object Name', 'Name', item.name) or { return }
			if !valid_name(name) {
				app.notify('Enter a nonempty name on one line', 2000)
				return
			}
			item.name = name.trim_space()
		}
		.location {
			space := if item.parent == 0 { 'world' } else { 'parent' }
			item.transform.position = ask_vector(mut app, owner, 'Location', 'X Y Z in ${space} coordinates', item.transform.position) or { return }
		}
		.rotation {
			current := item.transform.rotation.scale(degrees)
			value := ask_vector(mut app, owner, 'Rotation', 'X Y Z in degrees', current) or { return }
			if value == current { return }
			item.transform.rotation = value.scale(1 / degrees)
		}
		.scale {
			current := item.transform.scale_xyz.scale(item.transform.scale)
			scale := ask_vector(mut app, owner, 'Scale XYZ', 'X Y Z from 0.05 to 1000', current) or { return }
			if scale == current { return }
			if !valid_scale(scale) {
				app.notify('Each axis must be between 0.05 and 1000', 2300)
				return
			}
			item.transform.scale = 1
			item.transform.scale_xyz = scale
		}
		.color { item.rgb = app.color_pick(owner, 'Object Color', item.rgb) or { return } }
		.texture {
			texture = e.choose_texture(mut item, mut app) or {
				app.msgbox_for(owner, 'Texture', err.msg())
				return
			}
		}
		.intensity {
			item.intensity = ask_number(mut app, owner, 'Intensity', item.intensity, 0, 100) or { return }
		}
		.light_range {
			item.light_range = ask_number(mut app, owner, 'Light Range', item.light_range, 0.05, 20000) or { return }
		}
		.fog_radius {
			item.fog_radius = ask_number(mut app, owner, 'Fog Radius', item.fog_radius, 0.05, 20000) or { return }
		}
		.fog_density {
			item.fog_density = ask_number(mut app, owner, 'Fog Density', item.fog_density, 0, 100) or { return }
		}
		.visibility { item.hidden = !item.hidden }
		else { return }
	}
	if item == original { return }
	e.record_edit('Set ${action.field_label()} for ${original.name}')
	if action == .texture {
		if item.texture_kind == .solid {
			e.textures.delete(item.id)
		} else {
			e.textures[item.id] = texture
		}
	}
	e.project.entities[e.selected] = item
	e.changed()
}

fn (e &Editor) choose_texture(mut item Entity, mut app vtk.App) !v3d.Texture {
	choice := app.list_choice_for(e.window, 'Texture', ['None', 'Checker', 'Load Image…'], int(item.texture_kind))
	match choice {
		0, 1 {
			item.image_name = ''
			item.image_data = ''
			item.texture_kind = if choice == 1 { .checker } else { .solid }
			return if choice == 1 { checker_texture } else { v3d.Texture{} }
		}
		2 {
			path := app.file_pick_for(e.window, e.directory()) or { return v3d.Texture{} }
			name := os.file_name(path)
			if !valid_name(name) || os.file_size(path) > max_image_bytes {
				return error('Select an image up to 16 MiB with a one-line filename')
			}
			bytes := os.read_bytes(path)!
			image := decode_image(bytes)!
			item.texture_kind = .image
			item.image_name = name
			item.image_data = base64.encode(bytes)
			return image
		}
		else { return v3d.Texture{} }
	}
}

fn (mut e Editor) edit_render(action Action, mut app vtk.App) {
	mut settings := e.project.render
	owner := e.window
	match action {
		.shading { settings.unlit = !settings.unlit }
		.ambient {
			settings.ambient = ask_number(mut app, owner, 'Ambient Light', settings.ambient, 0, 2) or { return }
		}
		.background {
			settings.background = app.color_pick(owner, 'Background Color', settings.background) or { return }
		}
		.exposure {
			settings.exposure = ask_number(mut app, owner, 'Exposure', settings.exposure, 0.05, 8) or { return }
		}
		.bloom {
			settings.bloom = ask_number(mut app, owner, 'Bloom', settings.bloom, 0, 4) or { return }
		}
		.filtering { settings.linear = !settings.linear }
		.grid { settings.grid = !settings.grid }
		.light_guides { settings.light_guides = !settings.light_guides }
		.shadows { settings.shadows = !settings.shadows }
		.fog { settings.fog = !settings.fog }
		.display {
			choice := app.list_choice_for(owner, 'Viewport Display', display_labels, int(settings.display))
			settings.display = DisplayMode.from(choice) or { return }
		}
		.color_depth {
			choice := app.list_choice_for(owner, 'Viewport Color Depth', color_depth_labels,
				int(settings.color_depth))
			settings.color_depth = stiv.ColorDepth.from(choice) or { return }
		}
		else { return }
	}
	if settings == e.project.render { return }
	e.record_edit('Set ${action.field_label()}')
	e.project.render = settings
	e.changed()
}

fn valid_scale(scale v3d.Vec3) bool {
	return [scale.x, scale.y, scale.z].all(it >= 0.05 && it <= 1000)
}

fn ask_number(mut app vtk.App, owner &vtk.Ctl, title string, value f32, low f32, high f32) ?f32 {
	input := app.prompt_for(owner, title, 'Enter a value from ${low} to ${high}', value.str())?
	number := strconv.atof64(input.trim_space()) or { math.nan() }
	if !(number >= low && number <= high) {
		app.notify('Enter a number from ${low} to ${high}', 2400)
		return none
	}
	return f32(number)
}

fn ask_vector(mut app vtk.App, owner &vtk.Ctl, title string, label string, v v3d.Vec3) ?v3d.Vec3 {
	input := app.prompt_for(owner, title, label, '${v.x} ${v.y} ${v.z}')?
	parts := input.replace(',', ' ').fields()
	if parts.len == 3 {
		x := strconv.atof64(parts[0]) or { math.nan() }
		y := strconv.atof64(parts[1]) or { math.nan() }
		z := strconv.atof64(parts[2]) or { math.nan() }
		result := v3d.vec3(f32(x), f32(y), f32(z))
		if finite_vector(result) {
			return result
		}
	}
	app.notify('Enter three finite numbers', 2400)
	return none
}
