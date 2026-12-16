module gltf

import encoding.base64
import encoding.binary
import json2
import math
import os
import v3d

struct Asset {
	version string
}

struct Buffer {
	uri    string
	length int @[json: 'byteLength']
}

struct BufferView {
	buffer int = -1
	offset int @[json: 'byteOffset']
	length int @[json: 'byteLength']
	stride int @[json: 'byteStride']
}

struct Accessor {
	view      int = -1 @[json: 'bufferView']
	offset    int      @[json: 'byteOffset']
	component int      @[json: 'componentType']
	count     int
	kind      string @[json: 'type']
	sparse    string @[raw]
}

struct Primitive {
	attributes map[string]int
	indices    int = -1
	mode       int = 4
}

struct MeshDef {
	primitives []Primitive
}

struct Document {
	asset     Asset
	buffers   []Buffer
	views     []BufferView @[json: 'bufferViews']
	accessors []Accessor
	meshes    []MeshDef
}

struct Column {
	data      []u8
	count     int
	component int
	stride    int
}

fn column(doc &Document, buffers [][]u8, index int, kind string) !Column {
	if index < 0 || index >= doc.accessors.len { return error('invalid accessor') }
	a := doc.accessors[index]
	if a.view < 0 || a.view >= doc.views.len || a.kind != kind || a.count <= 0 || a.sparse != '' {
		return error('invalid or unsupported accessor')
	}
	view := doc.views[a.view]
	if view.buffer < 0 || view.buffer >= buffers.len { return error('invalid buffer index') }
	data := buffers[view.buffer]
	if view.offset < 0 || view.length <= 0 || view.offset > data.len - view.length || a.offset < 0 {
		return error('invalid buffer view')
	}
	size := match kind {
		'VEC3', 'VEC2' {
			if a.component != 5126 { return error('expected float32 attributes') }
			if kind == 'VEC3' { 12 } else { 8 }
		}
		else {
			match a.component {
				5121 { 1 }
				5123 { 2 }
				5125 { 4 }
				else { return error('expected unsigned indices') }
			}
		}
	}
	stride := if view.stride == 0 { size } else { view.stride }
	if stride < size || stride > 252 || a.offset > view.length - size
		|| a.count - 1 > (view.length - size - a.offset) / stride {
		return error('accessor outside buffer view')
	}
	return Column{data[view.offset + a.offset..view.offset + view.length], a.count, a.component, stride}
}

fn (c &Column) number(i int, axis int) !f32 {
	n := math.f32_from_bits(binary.little_endian_u32_at(c.data, i * c.stride + axis * 4))
	if !math.is_finite(n) { return error('non-finite attribute') }
	return n
}

fn (c &Column) vector(i int) !v3d.Vec3 {
	return v3d.vec3(c.number(i, 0)!, c.number(i, 1)!, c.number(i, 2)!)
}

fn (c &Column) index(i int) u32 {
	at := i * c.stride
	return match c.component {
		5121 { u32(c.data[at]) }
		5123 { u32(binary.little_endian_u16_at(c.data, at)) }
		else { binary.little_endian_u32_at(c.data, at) }
	}
}

fn geometry(doc &Document, buffers [][]u8, p Primitive) !v3d.Mesh {
	if p.mode != 4 { return error('only triangle primitives are supported') }
	pos := p.attributes['POSITION'] or { return error('missing POSITION') }
	positions := column(doc, buffers, pos, 'VEC3')!
	mut normals := Column{}
	mut uv := Column{}
	if n := p.attributes['NORMAL'] {
		normals = column(doc, buffers, n, 'VEC3')!
		if normals.count != positions.count { return error('wrong normal count') }
	}
	if t := p.attributes['TEXCOORD_0'] {
		uv = column(doc, buffers, t, 'VEC2')!
		if uv.count != positions.count { return error('wrong UV count') }
	}
	mut vertices := []v3d.Vertex{cap: positions.count}
	for i in 0 .. positions.count {
		vertices << v3d.Vertex{
			position: positions.vector(i)!
			normal:   if normals.count > 0 { normals.vector(i)! } else { v3d.Vec3{} }
			u:        if uv.count > 0 { uv.number(i, 0)! } else { f32(0) }
			v:        if uv.count > 0 { uv.number(i, 1)! } else { f32(0) }
		}
	}
	mut indices := []u32{}
	if p.indices == -1 {
		indices = []u32{len: vertices.len, init: u32(index)}
	} else {
		elements := column(doc, buffers, p.indices, 'SCALAR')!
		indices = []u32{len: elements.count, init: elements.index(index)}
	}
	mesh := v3d.indexed_mesh(vertices, indices)!
	if normals.count > 0 { return mesh }
	// Split corners for flat normals without losing authored texture coordinates.
	mut triangles := []v3d.Triangle{cap: mesh.triangle_count()}
	for i in 0 .. mesh.triangle_count() {
		t := mesh.triangle_at(i) or { return error('invalid triangle') }
		n := (t.b.position - t.a.position).cross(t.c.position - t.a.position).normalized()
		triangles << v3d.Triangle{
			a: v3d.Vertex{ ...t.a, normal: n }
			b: v3d.Vertex{ ...t.b, normal: n }
			c: v3d.Vertex{ ...t.c, normal: n }
		}
	}
	return v3d.Mesh{ triangles: triangles }
}

fn unpack(data []u8) !(string, []u8) {
	if data.len < 4 || data[..4].bytestr() != 'glTF' { return data.bytestr(), []u8{} }
	if data.len < 20 || binary.little_endian_u32_at(data, 4) != 2
		|| binary.little_endian_u32_at(data, 8) != data.len
		|| data[16..20].bytestr() != 'JSON' {
		return error('invalid GLB header')
	}
	size := int(binary.little_endian_u32_at(data, 12))
	if size < 0 || size > data.len - 20 { return error('invalid JSON chunk') }
	end := 20 + size
	text := data[20..end].bytestr()
	if end == data.len { return text, []u8{} }
	if data.len - end < 8 || binary.little_endian_u32_at(data, end + 4) != 0x004e4942 {
		return error('expected GLB binary chunk')
	}
	length := int(binary.little_endian_u32_at(data, end))
	if length < 0 || length > data.len - end - 8 { return error('invalid binary chunk') }
	return text, data[end + 8..end + 8 + length]
}

fn buffer_bytes(uri string, dir string, chunk []u8) ![]u8 {
	if uri == '' { return chunk }
	if uri.starts_with('data:') && uri.contains(';base64,') {
		return base64.decode_strict(uri.all_after(';base64,'))
	}
	if dir == '' || uri.contains(':') || uri.contains('\\') || uri.starts_with('/') || '..' in uri.split('/') {
		return error('expected a relative local buffer path')
	}
	return os.read_bytes(os.join_path(dir, uri))
}

fn decode(data []u8, dir string, mesh int, primitive int) !v3d.Mesh {
	text, chunk := unpack(data)!
	doc := json2.decode[Document](text)!
	if doc.asset.version != '2.0' || mesh < 0 || mesh >= doc.meshes.len
		|| primitive < 0 || primitive >= doc.meshes[mesh].primitives.len {
		return error('expected a glTF 2.0 mesh and primitive')
	}
	mut buffers := [][]u8{cap: doc.buffers.len}
	for b in doc.buffers {
		bytes := buffer_bytes(b.uri, dir, chunk)!
		if b.length <= 0 || b.length > bytes.len { return error('invalid buffer length') }
		buffers << bytes[..b.length]
	}
	return geometry(&doc, buffers, doc.meshes[mesh].primitives[primitive])
}

// parse accepts GLB and self-contained glTF data. It never opens external buffers.
pub fn parse(data []u8, mesh int, primitive int) !v3d.Mesh {
	return decode(data, '', mesh, primitive)
}

// load extracts a mesh primitive in local coordinates and resolves relative buffers.
pub fn load(path string, mesh int, primitive int) !v3d.Mesh {
	return decode(os.read_bytes(path)!, os.dir(path), mesh, primitive)
}
