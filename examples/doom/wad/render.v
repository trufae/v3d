module main

import math
import v3d

// ViewState mirrors the values the engine reports for the player's eyes.
struct ViewState {
mut:
	x     f32
	y     f32
	z     f32
	angle f32
	pitch f32
	valid bool
}

// Frustum culls whole sectors before they reach the rasterizer.
struct Frustum {
	eye     v3d.Vec3
	right   v3d.Vec3
	up      v3d.Vec3
	forward v3d.Vec3
	tan_h   f32
	tan_v   f32
	near    f32
	far     f32
}

fn C.v3d_doom_map_name(out &u8, capacity int) int

fn C.v3d_doom_view(out &f32) int

fn C.v3d_doom_sector_heights(out &f32, count int) int

fn C.v3d_doom_sector_count() int

fn C.v3d_doom_hud(out &int)

fn C.v3d_doom_things(out &f32, max_things int, names &u8, name_size int) int

// thing_capacity bounds the sprite list: the shareware maps peak well below it.
const thing_capacity = 1024
const thing_name_size = 8

// weapon_sprites maps weapontype_t to the sprite Doom uses in first person.
const weapon_sprites = ['PUNG', 'PISG', 'SHTG', 'CHGG', 'MISG', 'PLSG', 'BFGG', 'SAWG', 'SHT2']

struct DoomThing {
mut:
	name    string
	x       f32
	y       f32
	z       f32
	light   int
	texture v3d.Texture
	width   f32
	height  f32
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
	weapon           v3d.Texture
	weapon_w         f32
	weapon_h         f32
	height_buf       []f32
	frame            v3d.Frame
	scene            v3d.Scene
	view             ViewState
	camera           v3d.Camera
	frustum          Frustum
	objects          int
	triangles        int
	render_ms        f64
	dirty            []bool
}

fn new_renderer(paths []string, width int, height int) !DoomRenderer {
	set := open_wads(paths)!
	return DoomRenderer{
		set:         set
		textures:    load_textures(set)!
		thing_buf:   []f32{len: thing_capacity * 4}
		thing_names: []u8{len: thing_capacity * thing_name_size}
		frame:       v3d.new_frame(width, height)!
		scene:       v3d.Scene{
			background: v3d.color(0.0, 0.0, 0.0)
		}
	}
}

fn (mut renderer DoomRenderer) resize(width int, height int) ! {
	renderer.frame.resize(width, height)!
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
}

// read_things refreshes the sprite list and the first-person weapon texture.
fn (mut renderer DoomRenderer) read_things() {
	if renderer.thing_buf.len == 0 {
		return
	}
	count := int(C.v3d_doom_things(unsafe { &renderer.thing_buf[0] }, thing_capacity, unsafe {
		&renderer.thing_names[0]
	}, thing_name_size))
	mut things := []DoomThing{cap: count}
	for i in 0 .. count {
		name := renderer.thing_names[i * thing_name_size..i * thing_name_size +
			thing_name_size].bytestr().trim('\x00')
		sprite := renderer.textures.sprite(name)
		things << DoomThing{
			name:    name
			x:       renderer.thing_buf[i * 4]
			y:       renderer.thing_buf[i * 4 + 1]
			z:       renderer.thing_buf[i * 4 + 2]
			light:   int(renderer.thing_buf[i * 4 + 3])
			texture: sprite.tex
			width:   f32(sprite.width)
			height:  f32(sprite.height)
		}
	}
	if things.len != renderer.things.len {
		renderer.version++
	} else {
		for i, thing in things {
			known := renderer.things[i]
			if thing.x != known.x || thing.y != known.y || thing.z != known.z {
				renderer.version++
				break
			}
		}
	}
	renderer.things = things

	mut info := [13]int{}
	C.v3d_doom_hud(&info[0])
	weapon := if info[2] >= 0 && info[2] < weapon_sprites.len && info[0] > 0 {
		weapon_sprites[info[2]]
	} else {
		''
	}
	if weapon == '' {
		renderer.weapon = v3d.Texture{}
		return
	}
	sprite := renderer.textures.sprite(weapon + 'A0')
	renderer.weapon = sprite.tex
	renderer.weapon_w = f32(sprite.width)
	renderer.weapon_h = f32(sprite.height)
}

fn (mut renderer DoomRenderer) read_view() {
	mut buffer := [7]f32{}
	if C.v3d_doom_view(&buffer[0]) == 0 {
		renderer.view.valid = false
		return
	}
	changed := !renderer.view.valid || buffer[0] != renderer.view.x || buffer[1] != renderer.view.y
		|| buffer[2] != renderer.view.z || buffer[3] != renderer.view.angle
		|| buffer[4] != renderer.view.pitch
	if changed {
		renderer.version++
	}
	renderer.view = ViewState{
		x:     buffer[0]
		y:     buffer[1]
		z:     buffer[2]
		angle: buffer[3]
		pitch: buffer[4]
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
		return
	}
	renderer.read_view()
	renderer.read_things()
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
			fov:  fov
			near: 0.06
			far:  62
		}
	}
	camera.turn(f32(math.pi) / 2 - view.angle, view.pitch)
	return camera
}

fn frustum_for(camera v3d.Camera, width int, height int) Frustum {
	half_height := f32(height) * 0.5
	focal := half_height / math.tanf(camera.lens.fov * f32(math.pi / 360))
	return Frustum{
		eye:     camera.position
		right:   camera.right()
		up:      camera.up()
		forward: camera.forward()
		tan_h:   f32(width) * 0.5 / focal
		tan_v:   half_height / focal
		near:    camera.lens.near
		far:     camera.lens.far
	}
}

// visible reports whether any corner of the box can be inside the view.
fn (frustum &Frustum) visible(low v3d.Vec3, high v3d.Vec3) bool {
	mut z_min, mut z_max := math.max_f32, -math.max_f32
	mut right_min := math.max_f32
	mut left_max := -math.max_f32
	mut top_min := math.max_f32
	mut bottom_max := -math.max_f32
	for corner in 0 .. 8 {
		point := v3d.vec3(if corner & 1 == 0 { low.x } else { high.x },
			if corner & 2 == 0 { low.y } else { high.y },
			if corner & 4 == 0 { low.z } else { high.z })
		delta := point - frustum.eye
		z := delta.dot(frustum.forward)
		x := delta.dot(frustum.right)
		y := delta.dot(frustum.up)
		z_min = math.min(z_min, z)
		z_max = math.max(z_max, z)
		right_min = math.min(right_min, x - z * frustum.tan_h)
		left_max = math.max(left_max, x + z * frustum.tan_h)
		top_min = math.min(top_min, y - z * frustum.tan_v)
		bottom_max = math.max(bottom_max, y + z * frustum.tan_v)
	}
	if z_max < frustum.near || z_min > frustum.far {
		return false
	}
	if right_min > 0 || left_max < 0 || top_min > 0 || bottom_max < 0 {
		return false
	}
	return true
}

// doom_dim mimics Doom's light diminishing, which darkens with view distance.
fn doom_dim(fragment v3d.Fragment, base v3d.Color) v3d.Color {
	return base.scale(f32(1) / (f32(1) + fragment.depth * 0.05))
}

fn (renderer &DoomRenderer) material_for(part Part, light int) v3d.Material {
	bright := f32(0.25) + 0.75 * f32(light) / 255.0
	return v3d.Material{
		color:      v3d.color(bright, bright, bright)
		texture:    part.texture
		filter:     .nearest
		unlit:      true
		shader:     doom_dim
		alpha_test: if part.cutout { f32(0.5) } else { f32(0) }
	}
}

fn (mut renderer DoomRenderer) update_scene() {
	renderer.camera = renderer.camera_for(renderer.frame.width, renderer.frame.height)
	renderer.frustum = frustum_for(renderer.camera, renderer.frame.width, renderer.frame.height)
	mut objects := []v3d.Object{cap: renderer.objects}
	mut triangles := 0
	for i in 0 .. renderer.geometry.meshes.len {
		mesh := &renderer.geometry.meshes[i]
		if mesh.parts.len == 0 || !renderer.frustum.visible(mesh.low, mesh.high) {
			continue
		}
		for part in mesh.parts {
			if part.tris.len == 0 {
				continue
			}
			objects << v3d.Object{
				id:       u32(i + 1)
				mesh:     v3d.Mesh{
					triangles: part.tris
				}
				material: renderer.material_for(part, renderer.heights[i].light)
			}
			triangles += part.tris.len
		}
	}
	// Sprites are vertical billboards: the horizontal axis follows the camera and
	// the vertical one stays world up, which is how Doom draws its things.
	right := renderer.camera.right()
	for thing in renderer.things {
		if thing.width <= 0 || thing.height <= 0 {
			continue
		}
		position := world(thing.x, thing.y, thing.z)
		if !renderer.frustum.visible(position, v3d.vec3(position.x, position.y +
			thing.height * unit_scale, position.z)) {
			continue
		}
		half := right.scale(thing.width * unit_scale * 0.5)
		top := position.y + thing.height * unit_scale
		normal := v3d.vec3(-right.z, 0, right.x)
		quad := [
			make_tri(v3d.vec3(position.x - half.x, top, position.z - half.z), v3d.vec3(position.x +
				half.x, top, position.z + half.z), v3d.vec3(position.x + half.x, position.y,
				position.z + half.z), 0, 0, 1, 0, 1, 1, normal),
			make_tri(v3d.vec3(position.x - half.x, top, position.z - half.z), v3d.vec3(position.x +
				half.x, position.y, position.z + half.z), v3d.vec3(position.x - half.x,
				position.y, position.z - half.z), 0, 0, 1, 1, 0, 1, normal),
		]
		objects << v3d.Object{
			mesh:     v3d.Mesh{
				triangles: quad
			}
			material: sprite_material(thing.texture, thing.light)
		}
		triangles += 2
	}

	// The weapon is a billboard pinned in front of the camera.
	if renderer.weapon_w > 0 && renderer.weapon_h > 0 {
		forward := renderer.camera.forward()
		up := renderer.camera.up()
		// Match Doom's framing: the weapon hugs the bottom edge and is about a
		// fifth of the view width at 0.5 m from the eye.
		width := f32(0.19)
		height := width * renderer.weapon_h / renderer.weapon_w
		center := renderer.camera.position + forward.scale(0.5) + right.scale(0.04) - up.scale(0.30 - height * 0.5)
		half := right.scale(width * 0.5)
		uphalf := up.scale(height * 0.5)
		normal := forward.scale(-1)
		top_left := center - half + uphalf
		top_right := center + half + uphalf
		bottom_right := center + half - uphalf
		bottom_left := center - half - uphalf
		quad := [
			make_tri(top_left, top_right, bottom_right, 0, 0, 1, 0, 1, 1, normal),
			make_tri(top_left, bottom_right, bottom_left, 0, 0, 1, 1, 0, 1, normal),
		]
		objects << v3d.Object{
			mesh:     v3d.Mesh{
				triangles: quad
			}
			material: sprite_material(renderer.weapon, 255)
		}
		triangles += 2
	}

	renderer.scene.objects = objects
	renderer.objects = objects.len
	renderer.triangles = triangles
}

// sprite_material draws cutout art at the sector's light level.
fn sprite_material(texture v3d.Texture, light int) v3d.Material {
	bright := f32(0.45) + 0.55 * f32(light) / 255.0
	return v3d.Material{
		color:      v3d.color(bright, bright, bright)
		texture:    texture
		filter:     .nearest
		unlit:      true
		shader:     doom_dim
		alpha_test: 0.5
	}
}

// render draws one frame and reports whether anything changed since the last call.
fn (mut renderer DoomRenderer) render() !bool {
	renderer.sync()!
	if !renderer.loaded || !renderer.view.valid {
		renderer.camera = renderer.camera_for(renderer.frame.width, renderer.frame.height)
		renderer.frame.begin(renderer.camera, v3d.color(0.01, 0.012, 0.02))!
		renderer.frame.finish(v3d.PostProcess{})
		return true
	}
	if renderer.version == renderer.rendered_version {
		return false
	}
	renderer.rendered_version = renderer.version
	renderer.update_scene()
	renderer.frame.render_with_options(&renderer.scene, renderer.camera, v3d.RenderOptions{
		reflections:       false
		bump_mapping:      false
		bilinear_textures: false
		fog:               false
		shadows:           false
		post_process:      v3d.PostProcess{
			exposure: 0.6
		}
	})!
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
