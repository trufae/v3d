module v3d

import math

pub struct Transform {
pub mut:
	position Vec3
	rotation Vec3 // Radians around X, Y and Z, applied in that order.
	scale    f32 = 1 // Uniform scale in world units.
}

struct Pose {
	origin Vec3
	x      Vec3
	y      Vec3
	z      Vec3
	scale  f32
}

fn (t Transform) pose() Pose {
	sx, cx := math.sinf(t.rotation.x), math.cosf(t.rotation.x)
	sy, cy := math.sinf(t.rotation.y), math.cosf(t.rotation.y)
	sz, cz := math.sinf(t.rotation.z), math.cosf(t.rotation.z)
	return Pose{
		origin: t.position
		x:      vec3(cz * cy, sz * cy, -sy)
		y:      vec3(cz * sy * sx - sz * cx, sz * sy * sx + cz * cx, cy * sx)
		z:      vec3(cz * sy * cx + sz * sx, sz * sy * cx - cz * sx, cy * cx)
		scale:  t.scale
	}
}

fn (p Pose) rotate(v Vec3) Vec3 {
	return p.x.scale(v.x) + p.y.scale(v.y) + p.z.scale(v.z)
}

fn (p Pose) vertex(v Vertex) Vertex {
	normal := p.rotate(v.normal)
	return Vertex{p.origin + p.rotate(v.position).scale(p.scale), if p.scale < 0 {
		normal.scale(-1)
	} else {
		normal
	}, v.u, v.v}
}

fn (p Pose) bounds(b Aabb) Aabb {
	center := p.origin + p.rotate(b.min.scale(0.5) + b.max.scale(0.5)).scale(p.scale)
	h := b.max.scale(0.5) - b.min.scale(0.5)
	extent := (p.x.abs().scale(h.x) + p.y.abs().scale(h.y) + p.z.abs().scale(h.z)).scale(math.abs(p.scale))
	return Aabb{center - extent, center + extent}
}

fn (p Pose) triangle(t Triangle) Triangle {
	return Triangle{p.vertex(t.a), p.vertex(t.b), p.vertex(t.c)}
}
