module main

import v3d

struct PatchRef {
	x     int
	y     int
	patch int
}

struct WallDef {
	width   int
	height  int
	patches []PatchRef
}

struct WallTexture {
	tex    v3d.Texture
	width  int
	height int
}

struct SpritePatch {
	tex    v3d.Texture
	width  int
	height int
	left   int
	top    int
}

// TextureSet decodes the WAD's palette, flats and wall textures for v3d.
struct TextureSet {
mut:
	set     WadSet
	palette []u8
	pnames  []string
	defs    map[string]WallDef
	flats   map[string]v3d.Texture
	walls   map[string]WallTexture
	sprites map[string]SpritePatch
	missing v3d.Texture
}

fn decode_patch(data []u8, palette []u8) (int, int, []u8) {
	width := int(rd_i16(data, 0))
	height := int(rd_i16(data, 2))
	if width <= 0 || height <= 0 || width > 1024 || height > 1024 || data.len < 8 + width * 4 {
		return 0, 0, []u8{}
	}
	mut rgba := []u8{len: width * height * 4}
	for x in 0 .. width {
		column := rd_i32(data, 8 + x * 4)
		if column < 8 + width * 4 || column >= data.len {
			continue
		}
		mut at := column
		for at + 1 < data.len {
			top := int(data[at])
			at++
			if top == 0xff {
				break
			}
			length := int(data[at])
			at += 2 // length and the unused byte
			for i in 0 .. length {
				if at + i >= data.len {
					break
				}
				row := top + i
				if row >= height {
					continue
				}
				index := int(data[at + i])
				pixel := (row * width + x) * 4
				rgba[pixel] = palette[index * 3]
				rgba[pixel + 1] = palette[index * 3 + 1]
				rgba[pixel + 2] = palette[index * 3 + 2]
				rgba[pixel + 3] = 255
			}
			at += length + 1 // pixels and the trailing unused byte
		}
	}
	return width, height, rgba
}

fn load_texture_defs(set &WadSet, names []string) map[string]WallDef {
	mut defs := map[string]WallDef{}
	for name in names {
		data := set.lump(name) or { continue }
		count := rd_i32(data, 0)
		if count <= 0 || count > 4096 {
			continue
		}
		for i in 0 .. count {
			at := rd_i32(data, 4 + i * 4)
			if at <= 0 || at + 22 > data.len {
				continue
			}
			texture_name := lump_name(data, at)
			width := int(rd_i16(data, at + 12))
			height := int(rd_i16(data, at + 14))
			patch_count := int(rd_i16(data, at + 20))
			if width <= 0 || height <= 0 || patch_count < 0 {
				continue
			}
			mut patches := []PatchRef{cap: patch_count}
			for p in 0 .. patch_count {
				base := at + 22 + p * 10
				if base + 10 > data.len {
					break
				}
				patch := rd_u16(data, base + 4)
				patches << PatchRef{int(rd_i16(data, base)), int(rd_i16(data, base + 2)), int(patch)}
			}
			defs[texture_name] = WallDef{width, height, patches}
		}
	}
	return defs
}

fn load_texture_names(set &WadSet) []string {
	data := set.lump('PNAMES') or { return []string{} }
	count := rd_i32(data, 0)
	if count <= 0 || count > 10000 {
		return []string{}
	}
	mut names := []string{cap: count}
	for i in 0 .. count {
		names << lump_name(data, 4 + i * 8)
	}
	return names
}

fn load_textures(set WadSet) !TextureSet {
	palette_data := set.lump('PLAYPAL') or { return error('the WAD has no PLAYPAL') }
	if palette_data.len < 768 {
		return error('PLAYPAL is truncated')
	}
	// v3d treats texels as linear RGB and tone maps the result, as the other
	// examples do with PNG input, so the palette is passed through unchanged.
	mut palette := palette_data[0..768].clone()
	names := ['TEXTURE1', 'TEXTURE2'].filter(set.has(it))
	mut textures := TextureSet{
		set:     set
		palette: palette
		pnames:  load_texture_names(set)
		defs:    load_texture_defs(set, names)
	}
	textures.missing = v3d.texture(64, 64, []u8{len: 64 * 64 * 3, init: 0x60}) or {
		v3d.Texture{}
	}
	return textures
}

// wall returns a composited wall texture, decoding it on first use.
fn (mut set TextureSet) wall(name string) WallTexture {
	if name in set.walls {
		return set.walls[name]
	}
	if name !in set.defs {
		return WallTexture{set.missing, 64, 64}
	}
	def := set.defs[name]
	mut rgb := []u8{len: def.width * def.height * 3}
	mut alpha := []u8{len: def.width * def.height}
	for ref in def.patches {
		if ref.patch < 0 || ref.patch >= set.pnames.len {
			continue
		}
		patch_data := set.set.lump(set.pnames[ref.patch]) or { continue }
		width, height, rgba := decode_patch(patch_data, set.palette)
		for y in 0 .. height {
			for x in 0 .. width {
				source := (y * width + x) * 4
				if rgba[source + 3] == 0 {
					continue
				}
				tx := x + ref.x
				ty := y + ref.y
				if tx < 0 || ty < 0 || tx >= def.width || ty >= def.height {
					continue
				}
				target := (ty * def.width + tx) * 3
				rgb[target] = rgba[source]
				rgb[target + 1] = rgba[source + 1]
				rgb[target + 2] = rgba[source + 2]
				alpha[ty * def.width + tx] = 255
			}
		}
	}
	texture := v3d.texture_alpha(def.width, def.height, rgb, alpha) or { set.missing }
	result := WallTexture{texture, def.width, def.height}
	set.walls[name] = result
	return result
}

// sprite caches the exact patch selected by the engine, including its origin.
fn (mut set TextureSet) sprite(name string) SpritePatch {
	if name in set.sprites {
		return set.sprites[name]
	}
	data := set.set.lump(name) or { []u8{} }
	width, height, rgba := decode_patch(data, set.palette)
	if width == 0 {
		set.sprites[name] = SpritePatch{}
		return SpritePatch{}
	}
	mut rgb := []u8{len: width * height * 3}
	mut alpha := []u8{len: width * height}
	for i in 0 .. width * height {
		rgb[i * 3] = rgba[i * 4]
		rgb[i * 3 + 1] = rgba[i * 4 + 1]
		rgb[i * 3 + 2] = rgba[i * 4 + 2]
		alpha[i] = rgba[i * 4 + 3]
	}
	texture := v3d.texture_alpha(width, height, rgb, alpha) or { return SpritePatch{} }
	result := SpritePatch{texture, width, height, int(rd_i16(data, 4)), int(rd_i16(data, 6))}
	set.sprites[name] = result
	return result
}

// flat returns a 64x64 floor or ceiling texture by lump name.
fn (mut set TextureSet) flat(name string) v3d.Texture {
	if name in set.flats {
		return set.flats[name]
	}
	if name.starts_with('F_SKY') {
		// Sky flats are markers, so draw a flat night sky instead of a missing texture.
		mut rgb := []u8{len: flat_dimension * flat_dimension * 3}
		for i in 0 .. flat_dimension * flat_dimension {
			rgb[i * 3] = 18
			rgb[i * 3 + 1] = 24
			rgb[i * 3 + 2] = 42
		}
		texture := v3d.texture(flat_dimension, flat_dimension, rgb) or { set.missing }
		set.flats[name] = texture
		return texture
	}
	data := set.set.lump(name) or { return set.missing }
	texels := flat_dimension * flat_dimension
	if data.len < texels {
		return set.missing
	}
	mut rgb := []u8{len: texels * 3}
	for i in 0 .. texels {
		index := int(data[i])
		rgb[i * 3] = set.palette[index * 3]
		rgb[i * 3 + 1] = set.palette[index * 3 + 1]
		rgb[i * 3 + 2] = set.palette[index * 3 + 2]
	}
	texture := v3d.texture(flat_dimension, flat_dimension, rgb) or { set.missing }
	set.flats[name] = texture
	return texture
}
