module main

import os
import encoding.binary
import v3d
import v3d.obj
import v3d.gltf

fn test_obj_faces_and_errors() ! {
	mesh := obj.load(@VMODROOT + '/tests/data/quad.obj')!
	assert mesh.triangle_count() == 2
	t := mesh.triangle_at(1)?
	assert t.a.v == 1 && t.b.v == 0 && t.c.normal.z == 1
	if _ := obj.parse('v 0 0 0\nf 1 2 3') {
		assert false
	}
}

fn test_gltf_indices_and_missing_normals() ! {
	path := @VMODROOT + '/tests/data/triangle.gltf'
	mesh := gltf.load(path, 0, 0)!
	assert mesh.triangle_count() == 1
	t := mesh.triangle_at(0)?
	assert t.a.position == v3d.vec3(-1, -1, 0)
	assert t.c.normal.z == 1
	text := os.read_file(path)!
	if _ := gltf.parse(text.replace('"count": 3', '"count": 4').bytes(), 0, 0) {
		assert false
	}
	if _ := gltf.parse(text.bytes(), 1, 0) {
		assert false
	}
}

fn test_glb_interleaved_attributes() ! {
	mut text := '{"asset":{"version":"2.0"},"buffers":[{"byteLength":96}],"bufferViews":[{"buffer":0,"byteLength":96,"byteStride":32}],"accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"},{"bufferView":0,"byteOffset":12,"componentType":5126,"count":3,"type":"VEC3"},{"bufferView":0,"byteOffset":24,"componentType":5126,"count":3,"type":"VEC2"}],"meshes":[{"primitives":[{"attributes":{"POSITION":0,"NORMAL":1,"TEXCOORD_0":2}}]}]}'
	for text.len % 4 != 0 { text += ' ' }
	mut bytes := []u8{len: 28 + text.len + 96}
	for i, value in [u32(0x46546c67), 2, u32(bytes.len), u32(text.len), 0x4e4f534a] {
		binary.little_endian_put_u32_at(mut bytes, value, i * 4)
	}
	copy(mut bytes[20..], text.bytes())
	binary.little_endian_put_u32_at(mut bytes, 96, 20 + text.len)
	binary.little_endian_put_u32_at(mut bytes, 0x004e4942, 24 + text.len)
	for i, value in [f32(0), 0, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 1, 1, 0, 0, 1, 0, 0, 0, 1, 0,
		1] {
		binary.little_endian_put_f32_at(mut bytes, value, 28 + text.len + i * 4)
	}
	mesh := gltf.parse(bytes, 0, 0)!
	t := mesh.triangle_at(0)?
	assert t.b.position.x == 1 && t.b.u == 1 && t.c.v == 1 && t.a.normal.z == 1
	if _ := gltf.parse(bytes[..24], 0, 0) {
		assert false
	}
}
