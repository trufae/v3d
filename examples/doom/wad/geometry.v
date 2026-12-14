module main

import math
import v3d

// Part is one texture's worth of triangles inside a sector.
struct Part {
	tex     string
	texture v3d.Texture
	floor   bool
	// cutout enables alpha testing, which masked mid textures and sprites need.
	cutout bool
mut:
	tris []v3d.Triangle
}

struct SectorHeights {
	floor f32
	ceil  f32
	light int
}

struct SectorMesh {
mut:
	parts      []Part
	lights     []v3d.Light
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
	bottom     f32
	top        f32
	tex        string
	texture_y  f32
	bottom_peg bool
	cutout     bool
}

const dont_peg_top = u16(8)
const dont_peg_bottom = u16(16)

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
fn (level &DoomMap) wall_quad(line MapLine, side int, sidedef MapSide, span WallSpan, wall WallTexture) []v3d.Triangle {
	mut a := level.vertexes[line.v1]
	mut b := level.vertexes[line.v2]
	if side == 1 {
		a, b = b, a
	}
	tex_h := f32(wall.height)
	anchor := span.texture_y + sidedef.y_offset + if span.bottom_peg { tex_h } else { f32(0) }
	// A masked mid texture has one vertical copy within the portal.
	bottom := if span.cutout { math.max(span.bottom, anchor - tex_h) } else { span.bottom }
	top := if span.cutout { math.min(span.top, anchor) } else { span.top }
	if top <= bottom {
		return []
	}
	pa := world(a.x, a.y, bottom)
	pb := world(b.x, b.y, bottom)
	pc := world(b.x, b.y, top)
	pd := world(a.x, a.y, top)
	dx, dz := pb.x - pa.x, pb.z - pa.z
	length := math.sqrtf(dx * dx + dz * dz) / unit_scale
	u0 := sidedef.x_offset / f32(wall.width)
	u1 := (sidedef.x_offset + length) / f32(wall.width)
	v0 := (anchor - top) / tex_h
	v1 := (anchor - bottom) / tex_h
	normal := v3d.vec3(-dz, 0, dx).normalized()
	return [
		make_tri(pd, pb, pc, u0, v0, u1, v1, u1, v0, normal),
		make_tri(pd, pa, pb, u0, v0, u0, v1, u1, v1, normal),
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
	mesh.lights.clear()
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
			floor:   true
		}
	}
	if ceiling_tris.len > 0 && current.ceil > current.floor {
		mesh.parts << Part{
			tex:     definition.ceilpic
			tris:    ceiling_tris
			texture: textures.flat(definition.ceilpic)
		}
	}

	mut wall_groups := map[string]int{}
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
			peg_bottom := line.flags & dont_peg_bottom != 0
			if back >= 0 && back < heights.len {
				behind := heights[back]
				if behind.floor > current.floor + 0.01 {
					spans << WallSpan{current.floor, math.min(behind.floor, current.ceil), sidedef.bottom, if peg_bottom {
						current.ceil
					} else {
						behind.floor
					}, false, false}
				}
				if behind.ceil < current.ceil - 0.01 {
					peg_top := line.flags & dont_peg_top != 0
					spans << WallSpan{math.max(behind.ceil, current.floor), current.ceil, sidedef.top, if peg_top {
						current.ceil
					} else {
						behind.ceil
					}, !peg_top, false}
				}
				// The mid texture fills the opening; masked ones are alpha tested.
				mid_bottom := math.max(current.floor, behind.floor)
				mid_top := math.min(current.ceil, behind.ceil)
				if mid_top > mid_bottom + 0.01 {
					spans << WallSpan{mid_bottom, mid_top, sidedef.mid, if peg_bottom {
						mid_bottom
					} else {
						mid_top
					}, peg_bottom, true}
				}
			} else {
				spans << WallSpan{current.floor, current.ceil, sidedef.mid, if peg_bottom {
					current.floor
				} else {
					current.ceil
				}, peg_bottom, false}
			}
			for span in spans {
				if span.top - span.bottom <= 0.01 || span.tex == '' || span.tex == '-' {
					continue
				}
				wall := textures.wall(span.tex)
				quad := level.wall_quad(line, side_number, sidedef, span, wall)
				if quad.len == 0 {
					continue
				}
				if is_light_panel(span.tex) {
					mesh.lights << wall_light(span.tex, quad[0], current.light)
				}
				key := if span.cutout { span.tex + '/' } else { span.tex }
				if group := wall_groups[key] {
					mesh.parts[group].tris << quad
				} else {
					wall_groups[key] = mesh.parts.len
					mesh.parts << Part{
						tex:     span.tex
						texture: wall.tex
						cutout:  span.cutout
						tris:    quad
					}
				}
			}
		}
	}
	mesh.low = v3d.vec3(mesh.low.x, current.floor * unit_scale, mesh.low.z)
	mesh.high = v3d.vec3(mesh.high.x, current.ceil * unit_scale, mesh.high.z)
}
