module v3d_c

import math
import v3d

@[export: 'v3d_scene_set_environment']
fn set_environment(mut scene CScene, texture &v3d.Texture) bool {
	if !owns_scene(scene) || (!isnil(texture) && !owns_texture(texture)) { return false }
	scene.data.environment = if isnil(texture) { v3d.Texture{} } else { *texture }
	return true
}

@[export: 'v3d_scene_set_mirror']
fn set_mirror(mut scene CScene, plane &v3d.MirrorPlane) bool {
	if !owns_scene(scene) { return false }
	if isnil(plane) {
		scene.data.mirror = none
	} else {
		if !finite_vec(plane.point) || plane.normal.normalized() == (v3d.Vec3{}) {
			return fail(.invalid_argument, 'invalid mirror point or normal')
		}
		scene.data.mirror = *plane
	}
	return true
}

@[export: 'v3d_material_set_reflection']
fn set_reflection(mut material v3d.Material, mode i32, strength f32) bool {
	if !owns_material(material) { return false }
	if !math.is_finite(strength) || strength < 0 || strength > 1 {
		return fail(.invalid_argument, 'expected reflection strength in [0,1]')
	}
	kind := match mode {
		0 { v3d.ReflectionMode.environment }
		1 { v3d.ReflectionMode.scene }
		2 { v3d.ReflectionMode.planar }
		else { return fail(.invalid_argument, 'unknown reflection mode') }
	}
	material = v3d.Material{...material, reflection: v3d.Reflection{mode: kind, strength: strength}}
	return true
}
