module demo

import math
import v3d

fn checker_floor() v3d.Object {
	a, b := v3d.vec3(-12, 0, -15), v3d.vec3(-12, 0, 9)
	c, d := v3d.vec3(12, 0, 9), v3d.vec3(12, 0, -15)
	return v3d.Object{
		id:       1
		mesh:     v3d.Mesh{ triangles: [v3d.face(a, b, c), v3d.face(a, c, d)] }
		collider: v3d.aabb(a - v3d.vec3(0, 0.3, 0), c)
		material: v3d.Material{
			shader:     floor_checks
			unlit:      true
			reflection: v3d.Reflection{ strength: 0.38, mode: .planar }
		}
	}
}

fn floor_checks(f v3d.Fragment, _ v3d.Color) v3d.Color {
	return if dark_tile(f.position.x, f.position.z) {
		v3d.color(0.009, 0.009, 0.009)
	} else {
		v3d.color(0.88, 0.88, 0.88)
	}
}

fn dark_tile(x f32, y f32) bool {
	return (int(math.floor(x)) + int(math.floor(y))) % 2 != 0
}
