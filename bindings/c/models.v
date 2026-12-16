module v3d_c

import v3d
import v3d.obj
import v3d.gltf

fn model_error(message string) &v3d.Mesh {
	fail(.invalid_argument, message)
	return unsafe { nil }
}

@[export: 'v3d_mesh_load_obj']
fn load_obj(path &char) &v3d.Mesh {
	if isnil(path) { return model_error('missing OBJ path') }
	mesh := obj.load(unsafe { cstring_to_vstring(path) }) or { return model_error(err.msg()) }
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_parse_obj']
fn parse_obj(text &char) &v3d.Mesh {
	if isnil(text) { return model_error('missing OBJ data') }
	mesh := obj.parse(unsafe { cstring_to_vstring(text) }) or { return model_error(err.msg()) }
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_load_gltf']
fn load_gltf(path &char, mesh_index i32, primitive i32) &v3d.Mesh {
	if isnil(path) { return model_error('missing glTF path') }
	mesh := gltf.load(unsafe { cstring_to_vstring(path) }, mesh_index, primitive) or {
		return model_error(err.msg())
	}
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_parse_gltf']
fn parse_gltf(data &u8, length uint, mesh_index i32, primitive i32) &v3d.Mesh {
	if isnil(data) || length == 0 || length > max_i32 { return model_error('invalid glTF buffer') }
	mesh := gltf.parse(unsafe { data.vbytes(int(length)) }, mesh_index, primitive) or {
		return model_error(err.msg())
	}
	return retain_mesh(mesh)
}
