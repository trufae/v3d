module main

import math
import runtime
import v3d

// ViewState mirrors the values the engine reports for the player's eyes.
struct ViewState {
mut:
	x     f32
	y     f32
	z     f32
	angle f32
	valid bool
}

fn C.v3d_doom_map_name(out &u8, capacity int) int

fn C.v3d_doom_view(out &f32) int

fn C.v3d_doom_sector_heights(out &f32, count int) int

fn C.v3d_doom_sector_count() int

fn C.v3d_doom_level_time() int

fn C.v3d_doom_hud(out &i32)

fn C.v3d_doom_things(out &f32, max_things int, names &u8) int

// thing_capacity bounds the sprite list: the shareware maps peak well below it.
const thing_capacity = 1024
const thing_name_size = 8

struct DoomThing {
	name   string
	x      f32
	y      f32
	z      f32
	light  int
	flip   bool
	sprite SpritePatch
}

fn (thing &DoomThing) same_frame(other &DoomThing) bool {
	return thing.name == other.name && thing.x == other.x && thing.y == other.y
		&& thing.z == other.z && thing.light == other.light && thing.flip == other.flip
}

fn current_map_name() string {
	mut buffer := [16]u8{}
	if C.v3d_doom_map_name(&buffer[0], 16) == 0 {
		return ''
	}
	return buffer.bytestr().trim('\x00')
}

// DoomRenderer turns the loaded WAD map into a v3d scene and draws it.
struct DoomRenderer {
mut:
	set      WadSet
	map_name string
	loaded   bool
	// version counts view or geometry changes, so idle tics skip rasterizing.
	version          int
	rendered_version int
	level            DoomMap
	textures         TextureSet
	geometry         LevelGeometry
	heights          []SectorHeights
	things           []DoomThing
	thing_buf        []f32
	thing_names      []u8
	player_sprites   [player_sprite_count]PlayerSprite
	height_buf       []f32
	frame            v3d.Frame
	scene            v3d.Scene
	view             ViewState
	camera           v3d.Camera
	objects          int
	triangles        int
	render_ms        f64
	dirty            []bool
	hud              StatusBar
	engine_screen    bool
	engine_rgb       []u8
	settings         DoomSettings
	look_pitch       f32
	look_yaw         f32
	jump_pending     bool
	level_time       int
	muzzle_smoke     []SmokePuff
}

// At 320×200, more than six workers spend extra time on dispatch.
fn doom_workers() int {
	return math.min(runtime.nr_jobs(), 6)
}

fn new_renderer(paths []string, width int, height int) !DoomRenderer {
	set := open_wads(paths)!
	mut frame := v3d.new_frame(width, height)!
	frame.set_workers(doom_workers())!
	return DoomRenderer{
		set:         set
		textures:    load_textures(set)!
		thing_buf:   []f32{len: thing_capacity * 5}
		thing_names: []u8{len: thing_capacity * thing_name_size}
		frame:       frame
		scene:       v3d.Scene{
			background: v3d.color(0.0, 0.0, 0.0)
		}
	}
}

fn (mut renderer DoomRenderer) resize(width int, height int) ! {
	if width != renderer.frame.width || height != renderer.frame.height {
		renderer.frame.resize(width, height)!
		renderer.refresh()
	}
}

fn read_sector_heights() []SectorHeights {
	count := int(C.v3d_doom_sector_count())
	if count <= 0 {
		return []SectorHeights{}
	}
	mut buffer := []f32{len: count * 3}
	C.v3d_doom_sector_heights(unsafe { &buffer[0] }, count)
	mut heights := []SectorHeights{cap: count}
	for i in 0 .. count {
		heights << SectorHeights{buffer[i * 3], buffer[i * 3 + 1], int(buffer[i * 3 + 2])}
	}
	return heights
}

fn (mut renderer DoomRenderer) load_level(name string) ! {
	mut level := load_map(&renderer.set, name)!
	heights := read_sector_heights()
	if heights.len == 0 {
		return error('map ${name} has no sectors yet')
	}
	renderer.geometry = build_level(&level, heights, mut renderer.textures)
	renderer.level = level
	renderer.heights = heights
	renderer.height_buf = []f32{len: heights.len * 3}
	renderer.dirty = []bool{len: heights.len}
	renderer.map_name = name
	renderer.loaded = true
	renderer.set_pitch(0)
	renderer.muzzle_smoke.clear()
}

// read_things refreshes the world sprites.
fn (mut renderer DoomRenderer) read_things() {
	if renderer.thing_buf.len == 0 {
		return
	}
	count := int(C.v3d_doom_things(unsafe { &renderer.thing_buf[0] }, thing_capacity, unsafe {
		&renderer.thing_names[0]
	}))
	mut things := []DoomThing{cap: count}
	for i in 0 .. count {
		name := renderer.thing_names[i * thing_name_size..i * thing_name_size +
			thing_name_size].bytestr().trim('\x00')
		at := i * 5
		things << DoomThing{
			name:   name
			x:      renderer.thing_buf[at]
			y:      renderer.thing_buf[at + 1]
			z:      renderer.thing_buf[at + 2]
			light:  int(renderer.thing_buf[at + 3])
			flip:   renderer.thing_buf[at + 4] != 0
			sprite: renderer.textures.sprite(name)
		}
	}
	if things.len != renderer.things.len {
		renderer.version++
	} else {
		for i, thing in things {
			known := renderer.things[i]
			if !thing.same_frame(&known) {
				renderer.version++
				break
			}
		}
	}
	renderer.things = things
}

fn (mut renderer DoomRenderer) read_view() {
	mut buffer := [4]f32{}
	if C.v3d_doom_view(&buffer[0]) == 0 {
		renderer.view.valid = false
		return
	}
	changed := !renderer.view.valid || buffer[0] != renderer.view.x || buffer[1] != renderer.view.y
		|| buffer[2] != renderer.view.z || buffer[3] != renderer.view.angle
	if changed {
		renderer.version++
	}
	renderer.view = ViewState{
		x:     buffer[0]
		y:     buffer[1]
		z:     buffer[2]
		angle: buffer[3]
		valid: true
	}
}

// sync reloads the level on map changes and rebuilds sectors whose heights moved.
fn (mut renderer DoomRenderer) sync() ! {
	count := int(C.v3d_doom_sector_count())
	if count <= 0 {
		renderer.loaded = false
		return
	}
	name := current_map_name()
	if name == '' {
		renderer.loaded = false
		return
	}
	if !renderer.loaded || name != renderer.map_name || count != renderer.heights.len {
		renderer.load_level(name)!
		renderer.refresh()
	}
	renderer.read_view()
	renderer.read_things()
	flash := renderer.player_sprites[1]
	renderer.read_player_sprites()
	tic := int(C.v3d_doom_level_time())
	if tic < renderer.level_time {
		renderer.set_pitch(0)
		renderer.muzzle_smoke.clear()
	}
	if tic != renderer.level_time && renderer.settings.smoke {
		renderer.advance_smoke(tic, flash)
	}
	renderer.level_time = tic
	if renderer.dirty.len != count {
		renderer.dirty = []bool{len: count}
	}
	if renderer.height_buf.len != count * 3 {
		renderer.height_buf = []f32{len: count * 3}
	}
	C.v3d_doom_sector_heights(unsafe { &renderer.height_buf[0] }, count)
	mut changed := false
	for i in 0 .. count {
		floor := renderer.height_buf[i * 3]
		ceil := renderer.height_buf[i * 3 + 1]
		light := int(renderer.height_buf[i * 3 + 2])
		known := renderer.heights[i]
		if floor == known.floor && ceil == known.ceil && light == known.light {
			continue
		}
		renderer.heights[i] = SectorHeights{floor, ceil, light}
		renderer.dirty[i] = true
		for neighbor in renderer.geometry.neighbors[i] {
			if neighbor >= 0 && neighbor < renderer.dirty.len {
				renderer.dirty[neighbor] = true
			}
		}
		changed = true
	}
	if changed {
		renderer.version++
		for i in 0 .. count {
			if renderer.dirty[i] {
				rebuild_sector(&renderer.level, renderer.heights, mut renderer.textures, mut
					renderer.geometry.meshes[i], i)
				renderer.dirty[i] = false
			}
		}
	}
}

// camera_for keeps Doom's horizontal field of view and derives the vertical one.
fn (renderer &DoomRenderer) camera_for(width int, height int) v3d.Camera {
	half_horizontal := f32(math.pi / 4)
	tan_v := math.tanf(half_horizontal) * f32(height) / f32(width)
	fov := f32(2 * math.atan(f64(tan_v)) * 180 / math.pi)
	view := renderer.view
	mut camera := v3d.Camera{
		position: v3d.vec3(view.x * unit_scale, view.z * unit_scale, -view.y * unit_scale)
		lens:     v3d.Lens{
			fov:     fov
			near:    0.06
			far:     62
			shift_y: -f32(hud_height) / (2 * doom_screen_height)
		}
	}
	camera.turn(f32(math.pi) / 2 - view.angle, renderer.look_pitch)
	return camera
}

// doom_dim mimics Doom's light diminishing, which darkens with view distance.
fn doom_dim(fragment v3d.Fragment, base v3d.Color) v3d.Color {
	return base.scale(f32(1) / (f32(1) + fragment.depth * 0.05))
}

fn (renderer &DoomRenderer) material_for(part Part, light int, reflection f32) v3d.Material {
	bright := f32(0.25) + 0.75 * f32(light) / 255.0
	sky := part.tex.starts_with('F_SKY')
	fixture := renderer.settings.lights && is_light_panel(part.tex)
	luminance := if fixture { bright * 2.4 } else { bright }
	return v3d.Material{
		color:      v3d.color(luminance, luminance, luminance)
		texture:    part.texture
		filter:     .nearest
		unlit:      !renderer.settings.lights || sky || fixture
		no_shadow:  sky
		shader:     doom_dim
		shader_thread_safe: true
		alpha_test: if part.cutout { f32(0.5) } else { f32(0) }
		reflection: v3d.Reflection{ mode: .planar, strength: reflection }
	}
}

fn (mut renderer DoomRenderer) update_scene() ! {
	renderer.camera = renderer.camera_for(renderer.frame.width, renderer.frame.height)
	frustum := renderer.camera.frustum(renderer.frame.width, renderer.frame.height)!
	renderer.scene.ambient = v3d.color(0.42, 0.44, 0.49)
	renderer.scene.lights = renderer.scene_lights(&frustum)
	renderer.scene.mirror = renderer.floor_mirror(&frustum)
	renderer.scene.fog_volumes = renderer.smoke_volumes(&frustum)
	shadows := renderer.settings.lights && renderer.settings.shadows
	mut objects := []v3d.Object{cap: renderer.objects}
	mut shadow_objects := []v3d.Object{}
	mut triangles := 0
	for i in 0 .. renderer.geometry.meshes.len {
		mesh := &renderer.geometry.meshes[i]
		bounds := v3d.aabb(mesh.low, mesh.high)
		visible := frustum.intersects(bounds) || reflected_in_view(bounds, &frustum, renderer.scene.mirror)
		if !visible && (!shadows || !renderer.scene.lights.any(it.reaches(bounds))) {
			continue
		}
		for part in mesh.parts {
			if part.tris.len == 0 {
				continue
			}
			mut reflection := f32(0)
			if part.floor {
				if plane := renderer.scene.mirror {
					if mesh.low.y == plane.point.y {
						reflection = floor_reflectivity(part.tex)
					}
				}
			}
			object := v3d.Object{
				id:       u32(i + 1)
				mesh:     v3d.Mesh{
					triangles: part.tris
				}
				material: renderer.material_for(part, renderer.heights[i].light, reflection)
			}
			if visible {
				objects << object
				triangles += part.tris.len
			} else if !object.material.no_shadow {
				shadow_objects << object
			}
		}
	}
	// Sprites are vertical billboards: the horizontal axis follows the camera and
	// the vertical one stays world up, which is how Doom draws its things.
	right := renderer.camera.right()
	for thing in renderer.things {
		sprite := thing.sprite
		if sprite.width <= 0 || sprite.height <= 0 {
			continue
		}
		position := world(thing.x, thing.y, thing.z)
		top_left := position - right.scale(f32(sprite.left) * unit_scale) +
			v3d.vec3(0, f32(sprite.top) * unit_scale, 0)
		top_right := top_left + right.scale(f32(sprite.width) * unit_scale)
		down := v3d.vec3(0, -f32(sprite.height) * unit_scale, 0)
		bottom_left := top_left + down
		bottom_right := top_right + down
		bounds := v3d.aabb(top_left, bottom_right)
		visible := frustum.intersects(bounds) || reflected_in_view(bounds, &frustum, renderer.scene.mirror)
		casts_shadow := thing_light(&thing) == none
		if !visible && (!casts_shadow || !shadows
			|| !renderer.scene.lights.any(it.reaches(bounds))) {
			continue
		}
		u0, u1 := if thing.flip { f32(1), f32(0) } else { f32(0), f32(1) }
		normal := right.cross(v3d.vec3(0, 1, 0))
		quad := [
			make_tri(top_left, top_right, bottom_right, u0, 0, u1, 0, u1, 1, normal),
			make_tri(top_left, bottom_right, bottom_left, u0, 0, u1, 1, u0, 1, normal),
		]
		object := v3d.Object{
			mesh:     v3d.Mesh{
				triangles: quad
			}
			material: sprite_material(sprite.tex, thing.light, casts_shadow)
		}
		if visible {
			objects << object
			triangles += 2
		} else {
			shadow_objects << object
		}
	}

	renderer.scene.objects = objects
	renderer.scene.shadow_objects = shadow_objects
	renderer.objects = objects.len
	renderer.triangles = triangles
}

// sprite_material draws cutout art at the sector's light level.
fn sprite_material(texture v3d.Texture, light int, casts_shadow bool) v3d.Material {
	bright := f32(0.45) + 0.55 * f32(light) / 255.0
	return v3d.Material{
		color:      v3d.color(bright, bright, bright)
		texture:    texture
		filter:     .nearest
		unlit:      true
		no_shadow:  !casts_shadow
		shader:     doom_dim
		shader_thread_safe: true
		alpha_test: 0.5
	}
}

// render draws one frame and reports whether anything changed since the last call.
fn (mut renderer DoomRenderer) render() !bool {
	if C.v3d_doom_show_engine_screen() != 0 {
		renderer.engine_screen = true
		renderer.draw_engine_screen()!
		return true
	}
	if renderer.engine_screen {
		renderer.engine_screen = false
		renderer.refresh()
	}
	renderer.sync()!
	if !renderer.loaded || !renderer.view.valid {
		renderer.camera = renderer.camera_for(renderer.frame.width, renderer.frame.height)
		renderer.frame.begin(renderer.camera, v3d.color(0.01, 0.012, 0.02))!
		renderer.frame.finish(v3d.PostProcess{})
		return true
	}
	renderer.hud.read(renderer.textures.palette)!
	if renderer.version == renderer.rendered_version && !renderer.hud.changed {
		return false
	}
	renderer.update_scene()!
	renderer.scene.fog = if renderer.settings.fog {
		v3d.Fog{ color: v3d.color(0.035, 0.046, 0.069), density: 0.042 }
	} else {
		v3d.Fog{}
	}
	shadows := renderer.settings.lights && renderer.settings.shadows
	renderer.frame.render_with_options(&renderer.scene, renderer.camera, v3d.RenderOptions{
		reflections:       renderer.settings.reflections
		bump_mapping:      false
		bilinear_textures: false
		fog:               renderer.settings.fog || renderer.settings.smoke
		shadows:           shadows
		depth_prepass:     shadows
		post_process:      v3d.PostProcess{
			exposure: 0.72
			bloom:    if renderer.settings.lights { f32(0.55) } else { f32(0) }
		}
	})!
	renderer.draw_player_sprites()
	renderer.frame.overlay(&renderer.hud.texture, renderer.screen_rect(0, hud_top,
		doom_screen_width, hud_height), v3d.OverlayOptions{})
	renderer.rendered_version = renderer.version
	return true
}

// refresh forces the next render even when the view has not moved.
fn (mut renderer DoomRenderer) refresh() {
	renderer.version++
}

fn (mut renderer DoomRenderer) advance(max_ticks int) ! {
	for _ in 0 .. max_ticks {
		C.doomgeneric_Tick()
		renderer.sync() or {}
		if renderer.loaded && renderer.view.valid {
			return
		}
	}
	if !renderer.loaded {
		return error('Doom did not load a level')
	}
}
