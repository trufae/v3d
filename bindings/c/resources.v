module v3d_c

import math
import v3d

fn retain_mesh(mesh v3d.Mesh) &v3d.Mesh {
	handle := &v3d.Mesh{ ...mesh }
	mut ctx := current_context()
	ctx.meshes[uint(handle)] = handle
	return handle
}

fn copy_mesh(triangles &v3d.Triangle, count uint) !v3d.Mesh {
	if isnil(triangles) || count == 0 || count > uint(max_i32) / sizeof(v3d.Triangle) {
		return error('invalid triangle buffer')
	}
	return v3d.Mesh{ triangles: []v3d.Triangle{len: int(count), init: unsafe { triangles[index] }} }
}

@[export: 'v3d_mesh_new']
fn mesh_new(triangles &v3d.Triangle, count uint) &v3d.Mesh {
	mesh := copy_mesh(triangles, count) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_box']
fn mesh_box(size v3d.Vec3) &v3d.Mesh {
	return retain_mesh(v3d.box(size))
}

@[export: 'v3d_mesh_free']
fn mesh_free(mesh &v3d.Mesh) {
	if isnil(mesh) || !owns_mesh(mesh) { return }
	mut ctx := current_context()
	ctx.meshes.delete(uint(mesh))
}

fn copy_texture(width i32, height i32, rgb &u8, length uint) !v3d.Texture {
	if isnil(rgb) || length > max_i32 { return error('invalid texture data') }
	return v3d.texture(width, height, unsafe { rgb.vbytes(int(length)) })
}

@[export: 'v3d_texture_new']
fn texture_new(width i32, height i32, rgb &u8, length uint) &v3d.Texture {
	tex := copy_texture(width, height, rgb, length) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_texture(tex)
}

fn retain_texture(tex v3d.Texture) &v3d.Texture {
	handle := &v3d.Texture{ ...tex }
	mut ctx := current_context()
	ctx.textures[uint(handle)] = handle
	return handle
}

@[export: 'v3d_texture_free']
fn texture_free(tex &v3d.Texture) {
	if isnil(tex) || !owns_texture(tex) { return }
	mut ctx := current_context()
	ctx.textures.delete(uint(tex))
}

@[export: 'v3d_material_new']
fn material_new(color v3d.Color, unlit bool, reflection f32) &v3d.Material {
	return retain_material(v3d.Material{
		color: color
		unlit: unlit
		reflection: v3d.Reflection{ mode: .scene, strength: reflection }
	})
}

fn retain_material(value v3d.Material) &v3d.Material {
	handle := &v3d.Material{ ...value }
	mut ctx := current_context()
	ctx.materials[uint(handle)] = handle
	return handle
}

@[export: 'v3d_material_free']
fn material_free(material &v3d.Material) {
	if isnil(material) || !owns_material(material) { return }
	mut ctx := current_context()
	ctx.materials.delete(uint(material))
}

@[export: 'v3d_material_set_texture']
fn material_set_texture(mut material v3d.Material, texture &v3d.Texture, bilinear bool) bool {
	if !owns_material(material) || (!isnil(texture) && !owns_texture(texture)) { return false }
	material = v3d.Material{
		...material
		texture: if isnil(texture) { v3d.Texture{} } else { *texture }
		filter: if bilinear { v3d.TextureFilter.linear } else { .nearest }
	}
	return true
}

@[export: 'v3d_scene_add_instance']
fn add_instance(mut scene CScene, id u32, mesh &v3d.Mesh, material &v3d.Material) bool {
	if !owns_mesh(mesh) || !owns_material(material) { return false }
	if !can_add(scene, id) { return false }
	scene.add(v3d.Object{ id: id, mesh: *mesh, material: *material })
	return true
}

@[export: 'v3d_scene_apply_material']
fn apply_material(mut scene CScene, id u32, material &v3d.Material) bool {
	if !owns_material(material) { return false }
	i := object_index(scene, id) or { return false }
	scene.data.objects[i].material = *material
	return true
}

@[export: 'v3d_texture_alpha']
fn texture_alpha(width i32, height i32, rgb &u8, length uint, alpha &u8, alpha_length uint) &v3d.Texture {
	if isnil(rgb) || isnil(alpha) || length > max_i32 || alpha_length == 0 || alpha_length > max_i32 {
		fail(.invalid_argument, 'invalid color or alpha buffer')
		return unsafe { nil }
	}
	tex := v3d.texture_alpha(width, height, unsafe { rgb.vbytes(int(length)) },
		unsafe { alpha.vbytes(int(alpha_length)) }) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_texture(tex)
}

@[export: 'v3d_material_set_alpha_test']
fn set_alpha_test(mut material v3d.Material, threshold f32) bool {
	if !owns_material(material) { return false }
	if !math.is_finite(threshold) || threshold < 0 || threshold > 1 {
		return fail(.invalid_argument, 'expected a material and alpha threshold in [0,1]')
	}
	material = v3d.Material{ ...material, alpha_test: threshold }
	return true
}

@[export: 'v3d_mesh_indexed']
fn mesh_indexed(vertices &v3d.Vertex, vertex_count uint, indices &u32, index_count uint) &v3d.Mesh {
	if isnil(vertices) || isnil(indices) || vertex_count == 0 || vertex_count > uint(max_i32) / sizeof(v3d.Vertex)
		|| index_count == 0 || index_count % 3 != 0 || index_count > uint(max_i32) / sizeof(u32) {
		fail(.invalid_argument, 'invalid vertex or index buffer')
		return unsafe { nil }
	}
	verts := []v3d.Vertex{len: int(vertex_count), init: unsafe { vertices[index] }}
	faces := []u32{len: int(index_count), init: unsafe { indices[index] }}
	mesh := v3d.indexed_mesh(verts, faces) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_mesh(mesh)
}

@[export: 'v3d_material_set_blend']
fn set_blend(mut material v3d.Material, opacity f32, write_depth bool) bool {
	if !owns_material(material) { return false }
	if !math.is_finite(opacity) || opacity < 0 || opacity > 1 {
		return fail(.invalid_argument, 'expected a material and opacity in [0,1]')
	}
	material = v3d.Material{
		...material
		alpha_blend: true
		opacity: opacity
		blend_write_depth: write_depth
	}
	return true
}
