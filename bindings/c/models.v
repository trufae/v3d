module v3d_c

import v3d.obj
import v3d.gltf

@[export: 'v3d_mesh_load_obj']
fn load_obj(path &char) voidptr {
	if isnil(path) { return invalid_handle('missing OBJ path') }
	mesh := obj.load(unsafe { cstring_to_vstring(path) }) or { return invalid_handle(err.msg()) }
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_parse_obj']
fn parse_obj(text &char) voidptr {
	if isnil(text) { return invalid_handle('missing OBJ data') }
	mesh := obj.parse(unsafe { cstring_to_vstring(text) }) or { return invalid_handle(err.msg()) }
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_load_gltf']
fn load_gltf(path &char, mesh_index i32, primitive i32) voidptr {
	if isnil(path) { return invalid_handle('missing glTF path') }
	mesh := gltf.load(unsafe { cstring_to_vstring(path) }, mesh_index, primitive) or { return invalid_handle(err.msg()) }
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_parse_gltf']
fn parse_gltf(data &u8, length uint, mesh_index i32, primitive i32) voidptr {
	if isnil(data) || length == 0 || length > max_i32 { return invalid_handle('invalid glTF buffer') }
	mesh := gltf.parse(unsafe { data.vbytes(int(length)) }, mesh_index, primitive) or { return invalid_handle(err.msg()) }
	return retain_mesh(mesh)
}
