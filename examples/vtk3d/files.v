module main

import encoding.base64
import encoding.csv
import json2
import math
import os
import stbi
import v3d
import vtk

const max_image_bytes = 16 * 1024 * 1024
const max_image_size = 2048

fn load_project(path string) !(Project, map[u32]v3d.Texture) {
	mut project := json2.decode[Project](os.read_file(path)!)!
	if project.version !in [1, scene_version] {
		return error('Unsupported .vtk3d version ${project.version}')
	}
	if project.version == 1 {
		for mut item in project.entities { item.transform.scale_xyz = v3d.vec3(1, 1, 1) }
		project.version = scene_version
	}
	view := project.orbit
	if !finite_vector(view.target) || !math.is_finite(view.yaw) || !math.is_finite(view.pitch)
		|| math.abs(view.pitch) > orbit_pitch_limit || !(view.distance >= 0.3 && view.distance <= 20000) {
		return error('Invalid saved viewport camera')
	}
	settings := project.render
	if !(settings.ambient >= 0 && settings.ambient <= 2)
		|| !(settings.exposure >= 0.05 && settings.exposure <= 8)
		|| !(settings.bloom >= 0 && settings.bloom <= 4)
		|| settings.background < 0 || settings.background > 0xffffff {
		return error('Invalid saved render settings')
	}
	textures := validate_entities(project.entities)!
	return project, textures
}

fn validate_entities(items []Entity) !map[u32]v3d.Texture {
	mut ids := map[u32]int{}
	mut textures := map[u32]v3d.Texture{}
	for i, e in items {
		if e.id == 0 || e.id in ids || !valid_name(e.name) || e.rgb < 0 || e.rgb > 0xffffff
			|| !finite_vector(e.transform.position) || !finite_vector(e.transform.rotation)
			|| !valid_scale(e.transform.scale_xyz.scale(e.transform.scale)) || e.transform.scale <= 0
			|| !math.is_finite(e.intensity) || e.intensity < 0
			|| !math.is_finite(e.light_range) || e.light_range <= 0
			|| !(e.fog_radius > 0 && e.fog_radius <= 20000) || !(e.fog_density >= 0 && e.fog_density <= 100)
			|| (e.kind in [.prism, .pyramid] && (e.sides < 3 || e.sides > 64)) {
			return error('Invalid scene object: ${e.name}')
		}
		ids[e.id] = i
		for t in e.geometry {
			for vertex in triangle_corners(t) {
				if !finite_vector(vertex.position) || !finite_vector(vertex.normal) || !math.is_finite(vertex.u) || !math.is_finite(vertex.v) {
					return error('Invalid mesh geometry for ${e.name}')
				}
			}
		}
		match e.texture_kind {
			.solid {}
			.checker { textures[e.id] = checker_texture }
			.image {
				if !valid_name(e.image_name) || e.image_data.len > (max_image_bytes + 2) / 3 * 4 {
					return error('Invalid embedded texture for ${e.name}')
				}
				textures[e.id] = decode_image(base64.decode(e.image_data)) or {
					return error('${e.name}: ${err.msg()}')
				}
			}
		}
	}
	for e in items {
		mut ancestor := e.parent
		mut seen := {
			e.id: true
		}
		for ancestor != 0 {
			if ancestor in seen { return error('Group membership contains a cycle') }
			index := ids[ancestor] or { return error('Missing group for ${e.name}') }
			if items[index].kind != .group {
				return error('The parent of ${e.name} must be a group')
			}
			seen[ancestor] = true
			ancestor = items[index].parent
		}
	}
	return textures
}

fn finite_vector(v v3d.Vec3) bool {
	return math.is_finite(v.x) && math.is_finite(v.y) && math.is_finite(v.z)
}

fn valid_name(name string) bool {
	return name.trim_space() != '' && !name.contains_any('\r\n\x00')
}

fn decode_image(bytes []u8) !v3d.Texture {
	if bytes.len == 0 || bytes.len > max_image_bytes {
		return error('A texture must be a nonempty image up to 16 MiB')
	}
	info := stbi.info_from_memory(bytes.data, bytes.len)!
	if info.width > max_image_size || info.height > max_image_size {
		return error('Texture dimensions must be at most ${max_image_size} × ${max_image_size}')
	}
	image := stbi.load_from_memory(bytes.data, bytes.len, desired_channels: 3)!
	defer { image.free() }
	mut rgb := []u8{len: image.width * image.height * 3}
	for i in 0 .. rgb.len {
		value := unsafe { int(image.data[i]) }
		rgb[i] = u8((value * value + 127) / 255)
	}
	return v3d.texture(image.width, image.height, rgb)
}

const checker_texture = make_checker()

fn make_checker() v3d.Texture {
	size := 64
	mut rgb := []u8{cap: size * size * 3}
	for y in 0 .. size {
		for x in 0 .. size {
			value := if (x / 8 + y / 8) % 2 == 0 { u8(255) } else { u8(68) }
			rgb << [value, value, value]
		}
	}
	return v3d.texture(size, size, rgb) or { panic(err) }
}

fn save_project(path string, project &Project) ! {
	vtk.save_atomic(path, json2.encode(*project, prettify: true) + '\n')!
}

fn export_csv(path string, project &Project) ! {
	vtk.save_atomic_with(path, fn [project] (mut file os.File) ! {
		file.writeln('object_id,object_name,primitive,triangle,corner,x,y,z,nx,ny,nz,u,v,red,green,blue,texture')!
		for e in project.entities {
			if !e.kind.is_mesh() || !project.visible(e) {
				continue
			}
			mesh := project.world_mesh(e)
			mut writer := csv.new_writer(csv.WriterConfig{})
			texture := if e.texture_kind == .solid { '' } else { e.texture_label() }
			red, green, blue := ((e.rgb >> 16) & 255).str(), ((e.rgb >> 8) & 255).str(), (e.rgb & 255).str()
			for i, t in mesh.triangles {
				for corner, vertex in [t.a, t.b, t.c]! {
					p, n := vertex.position, vertex.normal
					writer.write([e.id.str(), e.name, e.kind.str(), i.str(), corner.str(), p.x.str(),
						p.y.str(), p.z.str(), n.x.str(), n.y.str(), n.z.str(), vertex.u.str(),
						vertex.v.str(), red, green, blue, texture])!
				}
			}
			file.write_string(writer.str())!
		}
	})!
}
