module v3d_c

import v3d
import math

fn add_local_light(mut s CScene, light v3d.Light) bool {
	if !owns_scene(s) { return false }
	light.validate() or { return fail(.invalid_argument, err.msg()) }
	s.data.lights << light
	return true
}

@[export: 'v3d_scene_add_spot_light']
fn spot_light(mut s CScene, p v3d.Vec3, d v3d.Vec3, color v3d.Color, intensity f32, radius f32, inner f32, outer f32, attenuation f32) bool {
	return add_local_light(mut s, v3d.Light{ kind: .spot, position: p, direction: d, color: color, intensity: intensity, range: radius, inner_angle: inner, outer_angle: outer, attenuation: attenuation })
}

@[export: 'v3d_scene_add_point_light_ex']
fn point_light_ex(mut s CScene, p v3d.Vec3, color v3d.Color, intensity f32, radius f32, attenuation f32) bool {
	return add_local_light(mut s, v3d.Light{ kind: .point, position: p, color: color, intensity: intensity, range: radius, attenuation: attenuation })
}

@[export: 'v3d_material_set_specular']
fn set_specular(mut m v3d.Material, strength f32, roughness f32) bool {
	if !owns_material(m) { return false }
	if !math.is_finite(strength) || !math.is_finite(roughness) || strength < 0 || strength > 1 || roughness < 0 || roughness > 1 {
		return fail(.invalid_argument, 'expected specular and roughness in [0,1]')
	}
	m = v3d.Material{ ...m, specular: strength, roughness: roughness }
	return true
}
