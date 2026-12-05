module main

import math
import v3d
import v3d.stiv

const scene_version = 2
const view_fov = f32(48)
const default_orbit = Orbit{
	target:   v3d.vec3(0, 0.9, 0)
	yaw:      0.55
	pitch:    0.36
	distance: 8.5
}
const cube_mesh = v3d.box(v3d.vec3(2, 2, 2))
const sphere_mesh = make_sphere(32, 16)

enum Primitive {
	cube
	sphere
	light
	prism
	pyramid
	torus
	plane
	fog_point
	group
	mesh
}

fn (kind Primitive) label() string {
	return match kind {
		.cube { 'Cube' }
		.sphere { 'Sphere' }
		.light { 'Point Light' }
		.prism { 'Prism' }
		.pyramid { 'Pyramid' }
		.torus { 'Torus' }
		.plane { 'Plane' }
		.fog_point { 'Fog Point' }
		.group { 'Group' }
		.mesh { 'Mesh' }
	}
}

fn (kind Primitive) is_mesh() bool {
	return kind !in [.light, .fog_point, .group]
}

enum TextureKind {
	solid
	checker
	image
}

struct RenderSettings {
mut:
	unlit        bool
	ambient      f32 = 0.26
	background   int = 0x191c23
	exposure     f32 = 1
	bloom        f32
	linear       bool = true
	grid         bool = true
	light_guides bool = true
	shadows      bool = true
	fog          bool = true
	display      DisplayMode
	color_depth  stiv.ColorDepth
}

struct Entity {
mut:
	id           u32
	name         string
	kind         Primitive
	transform    v3d.Transform
	rgb          int = 0xffffff
	texture_kind TextureKind
	image_name   string
	image_data   string
	intensity    f32 = 2.4
	light_range  f32 = 12
	fog_radius   f32 = 2
	fog_density  f32 = 0.35
	parent       u32
	hidden       bool
	sides        int = 6
	geometry     []v3d.Triangle
}

fn (e &Entity) mesh() v3d.Mesh {
	if e.geometry.len > 0 || e.kind == .mesh {
		return v3d.Mesh{ triangles: e.geometry }
	}
	return match e.kind {
		.cube { cube_mesh }
		.sphere { sphere_mesh }
		.prism { polygon_mesh(e.sides, false) }
		.pyramid { polygon_mesh(e.sides, true) }
		.torus { torus_mesh }
		.plane { plane_mesh }
		else { v3d.Mesh{} }
	}
}

fn (e &Entity) texture_label() string {
	return match e.texture_kind {
		.solid { 'None' }
		.checker { 'Checker' }
		.image { e.image_name }
	}
}

struct Orbit {
mut:
	target   v3d.Vec3
	yaw      f32
	pitch    f32
	distance f32
}

fn (o Orbit) camera() v3d.Camera {
	horizontal := math.cosf(o.pitch)
	offset := v3d.vec3(math.sinf(o.yaw) * horizontal, math.sinf(o.pitch), math.cosf(o.yaw) * horizontal)
	return v3d.look_at(o.target + offset.scale(o.distance), o.target, v3d.Lens{
		fov:  view_fov
		near: 0.05
		far:  50000
	})
}

struct Project {
mut:
	version  int
	entities []Entity
	orbit    Orbit = default_orbit
	render   RenderSettings
}

fn new_project(starter bool) Project {
	mut project := Project{ version: scene_version }
	if starter {
		project.entities = [
			Entity{
				id:        1
				name:      'Cube'
				rgb:       0xed9162
				transform: v3d.Transform{
					position: v3d.vec3(-1.3, 0.9, 0)
					rotation: v3d.vec3(0, 0.24, 0)
					scale:    0.9
				}
			},
			Entity{
				id:           2
				name:         'Sphere'
				kind:         .sphere
				rgb:          0x67c7e4
				texture_kind: .checker
				transform:    v3d.Transform{ position: v3d.vec3(1.25, 1, 0) }
			},
			Entity{
				id:        3
				name:      'Point Light'
				kind:      .light
				transform: v3d.Transform{ position: v3d.vec3(-2, 4.5, 3.2) }
			},
			Entity{
				id:        4
				name:      'Ground'
				kind:      .plane
				rgb:       0x7d899a
				transform: v3d.Transform{ position: v3d.vec3(0, -0.02, 0), scale: 12 }
			},
		]
	}
	return project
}

fn (p &Project) render_scene(textures map[u32]v3d.Texture) v3d.Scene {
	mut scene := v3d.Scene{
		ambient:    v3d.color(0.9, 0.97, 1.1).scale(p.render.ambient)
		background: linear_color(p.render.background)
	}
	for e in p.entities {
		if !p.visible(e) { continue }
		color := linear_color(e.rgb)
		if e.kind == .light {
			scene.lights << v3d.Light{
				kind:      .point
				position:  p.world_position(e)
				color:     color
				intensity: e.intensity
				range:     e.light_range
			}
			continue
		}
		if e.kind == .fog_point {
			scene.fog_volumes << v3d.FogVolume{
				position: p.world_position(e)
				radius:   e.fog_radius
				density:  e.fog_density
				color:    color
			}
		}
		if !e.kind.is_mesh() { continue }
		mesh, transform := if e.parent == 0 {
			e.mesh(), e.transform
		} else {
			p.world_mesh(e), v3d.Transform{}
		}
		scene.objects << v3d.Object{
			id:        e.id
			mesh:      mesh
			transform: transform
			material:  v3d.Material{
				color:   color
				texture: textures[e.id]
				filter:  .linear
				unlit:   p.render.unlit
			}
		}
	}
	return scene
}

fn linear_color(rgb int) v3d.Color {
	r, g, b := f32((rgb >> 16) & 255) / 255, f32((rgb >> 8) & 255) / 255, f32(rgb & 255) / 255
	return v3d.color(r * r, g * g, b * b)
}
