module v3d_c

import v3d

struct CMaterialDesc {
	color v3d.Color
	texture &v3d.Texture = unsafe { nil }
	bump_texture &v3d.Texture = unsafe { nil }
	reflection f32
	alpha_test f32
	opacity f32
	bump_strength f32
	unlit bool
	bilinear bool
	no_shadow bool
	alpha_blend bool
	blend_write_depth bool
}

@[export: 'v3d_material_desc_default']
fn material_desc_default() CMaterialDesc {
	m := v3d.Material{}
	return CMaterialDesc{
		color: m.color
		opacity: m.opacity
		bump_strength: m.bump.strength
	}
}

fn (d &CMaterialDesc) material() !v3d.Material {
	if isnil(d) { return error('missing material descriptor') }
	if (!isnil(d.texture) && !owns_texture(d.texture)) || (!isnil(d.bump_texture) && !owns_texture(d.bump_texture)) {
		return error('expected textures from the current context')
	}
	m := v3d.Material{
		color: d.color
		texture: if isnil(d.texture) { v3d.Texture{} } else { *d.texture }
		filter: if d.bilinear { v3d.TextureFilter.linear } else { .nearest }
		bump: v3d.BumpMap{
			texture: if isnil(d.bump_texture) { v3d.Texture{} } else { *d.bump_texture }
			strength: d.bump_strength
		}
		reflection: v3d.Reflection{mode: .scene, strength: d.reflection}
		unlit: d.unlit
		no_shadow: d.no_shadow
		alpha_test: d.alpha_test
		alpha_blend: d.alpha_blend
		opacity: d.opacity
		blend_write_depth: d.blend_write_depth
	}
	m.validate()!
	return m
}

@[export: 'v3d_material_create']
fn material_create(desc &CMaterialDesc) &v3d.Material {
	m := desc.material() or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_material(m)
}

@[export: 'v3d_scene_set_material_desc']
fn set_material_desc(mut scene CScene, id u32, desc &CMaterialDesc) bool {
	i := object_index(scene, id) or { return false }
	m := desc.material() or { return fail(.invalid_argument, err.msg()) }
	scene.data.objects[i].material = m
	return true
}
