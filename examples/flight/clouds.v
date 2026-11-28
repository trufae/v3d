module main

import math
import v3d

struct Cloud {
	center v3d.Vec3
	radius f32
	height f32
}

fn make_clouds(seed u64, coord ChunkCoord) []Cloud {
	if random_at(seed + 10, coord.x, coord.z) < 0.25 {
		return []
	}
	x := 32 + random_at(seed + 11, coord.x, coord.z) * (chunk_size - 64)
	z := 32 + random_at(seed + 12, coord.x, coord.z) * (chunk_size - 64)
	y := 52 + random_at(seed + 13, coord.x, coord.z) * 105
	width := 19 + random_at(seed + 14, coord.x, coord.z) * 16
	return [
		Cloud{v3d.vec3(x - width * 0.64, y, z), width, width * 0.37},
		Cloud{v3d.vec3(x + width * 0.57, y + 1, z + width * 0.32), width * 0.85, width * 0.35},
		Cloud{v3d.vec3(x - width * 0.04, y + width * 0.24, z - width * 0.16), width * 0.77, width * 0.46},
	]
}

struct CloudView {
	camera  v3d.Camera
	forward v3d.Vec3
	right   v3d.Vec3
	up      v3d.Vec3
	focal   f32
	density f32
}

fn paint_clouds(frame &v3d.Frame, camera v3d.Camera, terrain &Terrain, origin ChunkCoord, density f32, mut pixels []u8) {
	view := CloudView{
		camera:  camera
		forward: camera.forward()
		right:   camera.right()
		up:      camera.up()
		focal:   camera_focal(camera, frame.height)
		density: density
	}
	for chunk in terrain.chunks {
		offset := chunk.coord.offset(origin)
		for cloud in chunk.clouds {
			view.paint(frame, cloud, cloud.center + offset, mut pixels)
		}
	}
}

fn (view &CloudView) paint(frame &v3d.Frame, cloud Cloud, center v3d.Vec3, mut pixels []u8) {
	offset := center - view.camera.position
	depth := offset.dot(view.forward)
	min_depth := math.max(view.camera.lens.near, depth - cloud.extent(view.forward))
	max_depth := depth + cloud.extent(view.forward)
	if max_depth <= min_depth || min_depth >= view.camera.lens.far {
		return
	}
	left, right := cloud_span(offset.dot(view.right), cloud.extent(view.right), min_depth,
		max_depth, view.focal, frame.width)
	top, bottom := cloud_span(-offset.dot(view.up), cloud.extent(view.up), min_depth, max_depth,
		view.focal, frame.height)
	if left >= right || top >= bottom {
		return
	}

	// Scale to a unit sphere, so intersecting a camera ray is a quadratic.
	// The visible distance inside the cloud determines the opacity, including
	// when the camera starts inside. Opaque terrain and the plane stop the ray.
	scale := v3d.vec3(1 / cloud.radius, 1 / cloud.height, 1 / cloud.radius)
	eye := scaled(offset.scale(-1), scale)
	c := eye.dot(eye) - 1
	fog := min_depth * view.density
	visibility := f32(math.exp(-fog * fog))
	step := scaled(view.right.scale(1 / view.focal), scale)
	x := (f32(left) + 0.5 - f32(frame.width) * 0.5) / view.focal
	first_ray := view.forward + view.right.scale(x)
	cloud_rgb := [u8(224), 229, 238]!
	for y in top .. bottom {
		height := (f32(frame.height) * 0.5 - f32(y) - 0.5) / view.focal
		mut ray := scaled(first_ray + view.up.scale(height), scale)
		for column in left .. right {
			a := ray.dot(ray)
			b := eye.dot(ray)
			discriminant := b * b - a * c
			ray = ray + step
			if discriminant <= 0 {
				continue
			}
			root := math.sqrtf(discriminant)
			enter := math.max(view.camera.lens.near, (-b - root) / a)
			mut leave := math.min(view.camera.lens.far, (-b + root) / a)
			if hit := frame.pick(column, y) {
				leave = math.min(leave, hit.depth)
			}
			length := leave - enter
			if length <= 0 {
				continue
			}
			alpha := 0.66 * visibility * length / (length + 17)
			pixel := 3 * (y * frame.width + column)
			for channel in 0 .. 3 {
				index := pixel + channel
				pixels[index] = u8(mix(pixels[index], cloud_rgb[channel], alpha))
			}
		}
	}
}

fn (cloud Cloud) extent(axis v3d.Vec3) f32 {
	return scaled(axis, v3d.vec3(cloud.radius, cloud.height, cloud.radius)).length()
}

fn scaled(a v3d.Vec3, b v3d.Vec3) v3d.Vec3 {
	return v3d.vec3(a.x * b.x, a.y * b.y, a.z * b.z)
}

// Bounds of a view-space interval, projected at its nearest and farthest depths.
fn cloud_span(center f32, extent f32, near f32, far f32, focal f32, size int) (int, int) {
	lo, hi := center - extent, center + extent
	half := f32(size) * 0.5
	first := math.min(lo / near, lo / far) * focal + half
	last := math.max(hi / near, hi / far) * focal + half
	return int(math.clamp(math.floor(first), 0, size)), int(math.clamp(math.ceil(last), 0, size))
}
