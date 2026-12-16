module v3d_c

import v3d

type CShader = fn (fragment &v3d.Fragment, base v3d.Color, userdata voidptr) v3d.Color

@[export: 'v3d_material_set_shader']
fn set_shader(mut m v3d.Material, shader CShader, userdata voidptr) bool {
	if !owns_material(m) { return false }
	mut handler := ?v3d.Shader(none)
	if !isnil(shader) {
		handler = fn [shader, userdata] (fragment v3d.Fragment, base v3d.Color) v3d.Color {
			return shader(&fragment, base, userdata)
		}
	}
	m = v3d.Material{...m, shader: handler}
	return true
}
