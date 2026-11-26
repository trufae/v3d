module demo

import math
import v3d

fn surface(columns int, rows int, vertex fn (f32, f32) v3d.Vertex) []v3d.Triangle {
	stride := columns + 1
	mut vertices := []v3d.Vertex{cap: stride * (rows + 1)}
	for y in 0 .. rows + 1 {
		for x in 0 .. columns + 1 {
			vertices << vertex(f32(x) / columns, f32(y) / rows)
		}
	}
	mut triangles := []v3d.Triangle{cap: columns * rows * 2}
	for y in 0 .. rows {
		for x in 0 .. columns {
			i := y * stride + x
			a, b := vertices[i], vertices[i + 1]
			c, d := vertices[i + stride + 1], vertices[i + stride]
			triangles << v3d.Triangle{a, b, c}
			triangles << v3d.Triangle{a, c, d}
		}
	}
	return triangles
}

fn donut() v3d.Mesh {
	return v3d.Mesh{
		triangles: surface(40, 20, fn (u f32, v f32) v3d.Vertex {
			angle, cross := u * f32(2 * math.pi), v * f32(2 * math.pi)
			x, z := math.cosf(angle), math.sinf(angle)
			r, y := math.cosf(cross), math.sinf(cross)
			radius := 0.77 + 0.34 * r
			return v3d.Vertex{v3d.vec3(radius * x, 0.34 * y, radius * z), v3d.vec3(r * x, y, r * z), u, v}
		})
	}
}

struct Profile {
	radius f32
	y      f32
}

fn lathe(profile []Profile, columns int) []v3d.Triangle {
	return surface(columns, profile.len - 1, fn [profile] (u f32, v f32) v3d.Vertex {
		i := int(math.round(v * (profile.len - 1)))
		p := profile[i]
		before, after := profile[math.max(0, i - 1)], profile[math.min(profile.len - 1, i + 1)]
		angle := u * f32(2 * math.pi)
		x, z := math.cosf(angle), math.sinf(angle)
		dr, dy := after.radius - before.radius, after.y - before.y
		return v3d.Vertex{v3d.vec3(p.radius * x, p.y, p.radius * z), v3d.vec3(dy * x, -dr, dy * z).normalized(), u, v}
	})
}

// The four controls store center X/Y and the tube radius in Z.
fn tube(a v3d.Vec3, b v3d.Vec3, c v3d.Vec3, d v3d.Vec3) []v3d.Triangle {
	return surface(14, 18, fn [a, b, c, d] (u f32, v f32) v3d.Vertex {
		t := 1 - v
		p := a.scale(t * t * t) + b.scale(3 * t * t * v) + c.scale(3 * t * v * v) + d.scale(v * v * v)
		delta := (b - a).scale(t * t) + (c - b).scale(2 * t * v) + (d - c).scale(v * v)
		angle := u * f32(2 * math.pi)
		radial := v3d.vec3(-delta.y, delta.x, 0).normalized().scale(math.cosf(angle)) +
			v3d.vec3(0, 0, math.sinf(angle))
		return v3d.Vertex{v3d.vec3(p.x, p.y, 0) + radial.scale(p.z), radial, u, v}
	})
}

fn teapot() v3d.Mesh {
	mut triangles := lathe([Profile{0, 0.04}, Profile{0.43, 0.04}, Profile{0.61, 0.1},
		Profile{0.79, 0.22}, Profile{0.91, 0.41}, Profile{0.94, 0.62}, Profile{0.89, 0.81},
		Profile{0.77, 0.99}, Profile{0.58, 1.11}, Profile{0.42, 1.16}], 36)
	triangles << lathe([Profile{0.4, 1.14}, Profile{0.49, 1.18}, Profile{0.47, 1.23},
		Profile{0.37, 1.3}, Profile{0.24, 1.34}, Profile{0, 1.36}], 36)
	triangles << lathe([Profile{0.08, 1.34}, Profile{0.12, 1.38}, Profile{0.14, 1.44},
		Profile{0.1, 1.49}, Profile{0, 1.51}], 20)
	triangles << tube(v3d.vec3(0.69, 0.49, 0.29), v3d.vec3(1.34, 0.52, 0.19),
		v3d.vec3(1.27, 1.02, 0.1), v3d.vec3(1.75, 1.18, 0.12))
	triangles << tube(v3d.vec3(-0.69, 0.94, 0.13), v3d.vec3(-1.92, 1.6, 0.11),
		v3d.vec3(-1.95, 0.19, 0.11), v3d.vec3(-0.73, 0.34, 0.13))
	return v3d.Mesh{ triangles: triangles }
}
