module v3d

import math

pub struct Transform {
pub mut:
	position  Vec3
	rotation  Vec3 // Radians around X, Y and Z, applied in that order.
	scale     f32  = 1             // Uniform scale in world units.
	scale_xyz Vec3 = Vec3{1, 1, 1} // Additional scale along the local axes.
}

// effective_scale combines the two legacy fields into one local-axis scale.
pub fn (t Transform) effective_scale() Vec3 {
	return t.scale_xyz.scale(t.scale)
}

// set_scale replaces all three factors, including any previous uniform scale.
pub fn (mut t Transform) set_scale(scale Vec3) {
	if scale.x == scale.y && scale.y == scale.z {
		t.set_uniform_scale(scale.x)
		return
	}
	t.scale = 1
	t.scale_xyz = scale
}

pub fn (mut t Transform) set_uniform_scale(scale f32) {
	t.scale = scale
	t.scale_xyz = vec3(1, 1, 1)
}

pub fn transform_xyz(position Vec3, rotation Vec3, scale Vec3) Transform {
	mut t := Transform{position: position, rotation: rotation}
	t.set_scale(scale)
	return t
}

// point maps a local-space position into world space.
pub fn (t Transform) point(local Vec3) Vec3 {
	pose := t.pose()
	return pose.origin + pose.direction(local)
}

// local_vector reverses the linear part of an invertible transform.
pub fn (t Transform) local_vector(world Vec3) ?Vec3 {
	p := t.pose()
	if p.scale.x == 0 || p.scale.y == 0 || p.scale.z == 0 {
		return none
	}
	return vec3(world.dot(p.x) / p.scale.x, world.dot(p.y) / p.scale.y, world.dot(p.z) / p.scale.z)
}

// transformed returns the mesh in world space with its UVs preserved.
pub fn (m &Mesh) transformed(transform Transform) Mesh {
	pose := transform.pose()
	return Mesh{
		triangles: m.triangles.map(pose.triangle(it))
		vertices: m.vertices.map(pose.vertex(it))
		indices: m.indices
	}
}

struct Pose {
	composed bool
	nx Vec3
	ny Vec3
	nz Vec3
	origin Vec3
	x      Vec3
	y      Vec3
	z      Vec3
	scale  Vec3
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
		scale:  t.effective_scale()
	}
}

fn (p Pose) rotate(v Vec3) Vec3 {
	return p.x.scale(v.x) + p.y.scale(v.y) + p.z.scale(v.z)
}

fn (p Pose) direction(v Vec3) Vec3 {
	return p.rotate(vec3(v.x * p.scale.x, v.y * p.scale.y, v.z * p.scale.z))
}

fn (p Pose) vertex(v Vertex) Vertex {
	mut normal := p.rotate(v.normal)
	if p.composed {
		normal = (p.nx.scale(v.normal.x) + p.ny.scale(v.normal.y) + p.nz.scale(v.normal.z)).normalized()
	} else if p.scale.x == p.scale.y && p.scale.y == p.scale.z {
		if p.scale.x < 0 { normal = normal.scale(-1) }
	} else if p.scale.x != 0 && p.scale.y != 0 && p.scale.z != 0 {
		normal = p.rotate(vec3(v.normal.x / p.scale.x, v.normal.y / p.scale.y, v.normal.z / p.scale.z)).normalized()
	}
	return Vertex{p.origin + p.direction(v.position), normal, v.u, v.v}
}

fn (p Pose) bounds(b Aabb) Aabb {
	center := p.origin + p.direction(b.min.scale(0.5) + b.max.scale(0.5))
	h := b.max.scale(0.5) - b.min.scale(0.5)
	extent := p.x.abs().scale(math.abs(h.x * p.scale.x)) + p.y.abs().scale(math.abs(h.y * p.scale.y)) + p.z.abs().scale(math.abs(h.z * p.scale.z))
	return Aabb{center - extent, center + extent}
}

fn (p Pose) triangle(t Triangle) Triangle {
	return Triangle{p.vertex(t.a), p.vertex(t.b), p.vertex(t.c)}
}
