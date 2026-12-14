module main

import math
import v3d

// Part is one texture's worth of triangles inside a sector.
struct Part {
	tex     string
	tris    []v3d.Triangle
	texture v3d.Texture
	// cutout enables alpha testing, which masked mid textures and sprites need.
	cutout bool
}

struct SectorHeights {
	floor f32
	ceil  f32
	light int
}

struct SectorMesh {
mut:
	parts      []Part
	subsectors []int
	lines      []int
	// Footprint in world space with y = 0; rebuild_sector replaces y with the heights.
	low  v3d.Vec3
	high v3d.Vec3
}

struct LevelGeometry {
mut:
	meshes    []SectorMesh
	neighbors [][]int
}

struct WallSpan {
	bottom f32
	top    f32
	tex    string
	cutout bool
}

fn make_tri(a v3d.Vec3, b v3d.Vec3, c v3d.Vec3, ua f32, va f32, ub f32, vb f32, uc f32, vc f32, normal v3d.Vec3) v3d.Triangle {
	return v3d.Triangle{
		a: v3d.Vertex{a, normal, ua, va}
		b: v3d.Vertex{b, normal, ub, vb}
		c: v3d.Vertex{c, normal, uc, vc}
	}
}

fn vec_min(a v3d.Vec3, b v3d.Vec3) v3d.Vec3 {
	return v3d.vec3(math.min(a.x, b.x), math.min(a.y, b.y), math.min(a.z, b.z))
}

fn vec_max(a v3d.Vec3, b v3d.Vec3) v3d.Vec3 {
	return v3d.vec3(math.max(a.x, b.x), math.max(a.y, b.y), math.max(a.z, b.z))
}

// world converts Doom map coordinates to v3d space: x east, y up, z south.
fn world(x f32, y f32, height f32) v3d.Vec3 {
	return v3d.vec3(x * unit_scale, height * unit_scale, -y * unit_scale)
}

// subsector_polygon returns the convex outline the BSP assigned to a subsector.
fn (level &DoomMap) subsector_polygon(sub int) []MapPoint {
	if sub < 0 || sub >= level.polygons.len {
		return []MapPoint{}
	}
	return level.polygons[sub]
}

// wall_quad builds the textured quad of one sidedef between two heights.
fn (level &DoomMap) wall_quad(line MapLine, side int, bottom f32, top f32, tex_w f32, tex_h f32) []v3d.Triangle {
	mut a := level.vertexes[line.v1]
	mut b := level.vertexes[line.v2]
	if side == 1 {
		a, b = b, a
	}
	pa := world(a.x, a.y, bottom)
	pb := world(b.x, b.y, bottom)
	pc := world(b.x, b.y, top)
	pd := world(a.x, a.y, top)
	dx, dz := pb.x - pa.x, pb.z - pa.z
	length := math.sqrtf(dx * dx + dz * dz)
	u := length / math.max(tex_w, f32(1))
	v := (top - bottom) / math.max(tex_h, f32(1))
	normal := v3d.vec3(dz, 0, -dx).normalized()
	return [
		make_tri(pd, pc, pb, 0, 0, u, 0, u, v, normal),
		make_tri(pd, pb, pa, 0, 0, u, v, 0, v, normal),
	]
}

fn build_level(level &DoomMap, heights []SectorHeights, mut textures TextureSet) LevelGeometry {
	mut geometry := LevelGeometry{
		meshes:    []SectorMesh{len: level.sectors.len}
		neighbors: [][]int{len: level.sectors.len}
	}
	for sub in 0 .. level.subsectors.len {
		sector := level.sector_of(sub)
		if sector >= 0 && sector < geometry.meshes.len {
			geometry.meshes[sector].subsectors << sub
		}
	}
	for index, line in level.lines {
		mut sectors := []int{cap: 2}
		for side in [line.side0, line.side1] {
			if side < 0 || side >= level.sides.len {
				continue
			}
			sector := level.sides[side].sector
			if sector < 0 || sector >= geometry.meshes.len {
				continue
			}
			if index !in geometry.meshes[sector].lines {
				geometry.meshes[sector].lines << index
			}
			if sector !in sectors {
				sectors << sector
			}
		}
		if sectors.len == 2 {
			a, b := sectors[0], sectors[1]
			if b !in geometry.neighbors[a] {
				geometry.neighbors[a] << b
			}
			if a !in geometry.neighbors[b] {
				geometry.neighbors[b] << a
			}
		}
	}
	for i in 0 .. geometry.meshes.len {
		low, high := footprint(level, geometry.meshes[i].subsectors)
		geometry.meshes[i].low = low
		geometry.meshes[i].high = high
		rebuild_sector(level, heights, mut textures, mut geometry.meshes[i], i)
	}
	return geometry
}

// footprint returns the horizontal bounds of a sector's subsectors.
fn footprint(level &DoomMap, subsectors []int) (v3d.Vec3, v3d.Vec3) {
	mut low := v3d.vec3(math.max_f32, 0, math.max_f32)
	mut high := v3d.vec3(-math.max_f32, 0, -math.max_f32)
	for sub in subsectors {
		for point in level.subsector_polygon(sub) {
			low = vec_min(low, world(point.x, point.y, 0))
			high = vec_max(high, world(point.x, point.y, 0))
		}
	}
	if low.x > high.x {
		return v3d.vec3(0, 0, 0), v3d.vec3(0, 0, 0)
	}
	return low, high
}

fn rebuild_sector(level &DoomMap, heights []SectorHeights, mut textures TextureSet, mut mesh SectorMesh, index int) {
	mesh.parts = []
	if index < 0 || index >= heights.len {
		return
	}
	current := heights[index]
	mut floor_tris := []v3d.Triangle{}
	mut ceiling_tris := []v3d.Triangle{}
	for sub in mesh.subsectors {
		polygon := level.subsector_polygon(sub)
		if polygon.len < 3 {
			continue
		}
		for i in 1 .. polygon.len - 1 {
			a := polygon[0]
			b := polygon[i]
			c := polygon[i + 1]
			floor_tris << make_tri(world(a.x, a.y, current.floor),
				world(b.x, b.y, current.floor), world(c.x, c.y, current.floor), a.x /
					flat_dimension, a.y / flat_dimension, b.x / flat_dimension, b.y /
					flat_dimension, c.x / flat_dimension, c.y / flat_dimension, v3d.vec3(0, 1, 0))
			// Reverse the winding so the ceiling faces down.
			ceiling_tris << make_tri(world(a.x, a.y, current.ceil),
				world(c.x, c.y, current.ceil), world(b.x, b.y, current.ceil), a.x /
					flat_dimension, a.y / flat_dimension, c.x / flat_dimension, c.y /
					flat_dimension, b.x / flat_dimension, b.y / flat_dimension, v3d.vec3(0, -1, 0))
		}
	}
	definition := level.sectors[index]
	if floor_tris.len > 0 {
		mesh.parts << Part{
			tex:     definition.floorpic
			tris:    floor_tris
			texture: textures.flat(definition.floorpic)
		}
	}
	if ceiling_tris.len > 0 && current.ceil > current.floor {
		mesh.parts << Part{
			tex:     definition.ceilpic
			tris:    ceiling_tris
			texture: textures.flat(definition.ceilpic)
		}
	}

	mut wall_names := []string{}
	mut wall_tris := [][]v3d.Triangle{}
	mut wall_textures := []v3d.Texture{}
	mut wall_cutout := []bool{}
	for line_index in mesh.lines {
		line := level.lines[line_index]
		for side_number in 0 .. 2 {
			side := if side_number == 0 { line.side0 } else { line.side1 }
			if side < 0 || side >= level.sides.len {
				continue
			}
			sidedef := level.sides[side]
			if sidedef.sector != index {
				continue
			}
			other := if side_number == 0 { line.side1 } else { line.side0 }
			mut back := -1
			if other >= 0 && other < level.sides.len {
				back = level.sides[other].sector
			}
			mut spans := []WallSpan{}
			if back >= 0 && back < heights.len {
				behind := heights[back]
				if behind.floor > current.floor + 0.01 {
					spans << WallSpan{current.floor, behind.floor, sidedef.bottom, false}
				}
				if behind.ceil < current.ceil - 0.01 {
					spans << WallSpan{behind.ceil, current.ceil, sidedef.top, false}
				}
				// The mid texture fills the opening; masked ones are alpha tested.
				mid_bottom := math.max(current.floor, behind.floor)
				mid_top := math.min(current.ceil, behind.ceil)
				if mid_top > mid_bottom + 0.01 {
					spans << WallSpan{mid_bottom, mid_top, sidedef.mid, true}
				}
			} else {
				spans << WallSpan{current.floor, current.ceil, sidedef.mid, false}
			}
			for span in spans {
				if span.top - span.bottom <= 0.01 || span.tex == '' || span.tex == '-' {
					continue
				}
				wall := textures.wall(span.tex)
				quad := level.wall_quad(line, side_number, span.bottom, span.top, f32(wall.width),
					f32(wall.height))
				mut group := wall_names.index(span.tex)
				if group < 0 {
					wall_names << span.tex
					wall_tris << []v3d.Triangle{}
					wall_textures << wall.tex
					wall_cutout << span.cutout
					group = wall_names.len - 1
				} else if span.cutout {
					wall_cutout[group] = true
				}
				wall_tris[group] << quad
			}
		}
	}
	for i, name in wall_names {
		if wall_tris[i].len > 0 {
			mesh.parts << Part{
				tex:     name
				tris:    wall_tris[i]
				texture: wall_textures[i]
				cutout:  wall_cutout[i]
			}
		}
	}
	mesh.low = v3d.vec3(mesh.low.x, current.floor * unit_scale, mesh.low.z)
	mesh.high = v3d.vec3(mesh.high.x, current.ceil * unit_scale, mesh.high.z)
}
