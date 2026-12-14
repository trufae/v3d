module main

import math
import os

// Doom map units are inches; convert them to metres for the v3d scene.
const unit_scale = f32(0.0254)
// Flats are 64x64 texels and tile once per 64 map units.
const flat_dimension = 64

const map_lump_names = ['THINGS', 'LINEDEFS', 'SIDEDEFS', 'VERTEXES', 'SEGS', 'SSECTORS', 'NODES',
	'SECTORS', 'REJECT', 'BLOCKMAP']

fn rd_u16(data []u8, at int) u16 {
	if at < 0 || at + 2 > data.len {
		return 0
	}
	return u16(data[at]) | (u16(data[at + 1]) << 8)
}

fn rd_i16(data []u8, at int) i16 {
	return i16(rd_u16(data, at))
}

fn rd_i32(data []u8, at int) int {
	if at < 0 || at + 4 > data.len {
		return 0
	}
	return int(u32(data[at]) | (u32(data[at + 1]) << 8) | (u32(data[at + 2]) << 16) | (u32(data[at + 3]) << 24))
}

fn lump_name(data []u8, at int) string {
	return data[at..at + 8].bytestr().trim('\x00').to_upper()
}

struct Lump {
	name string
mut:
	data []u8
}

struct Wad {
	data  []u8
	lumps []Lump
}

fn read_wad(path string) !Wad {
	data := os.read_bytes(path)!
	if data.len < 12 {
		return error('${path}: too small to be a WAD')
	}
	magic := data[0..4].bytestr()
	if magic != 'IWAD' && magic != 'PWAD' {
		return error('${path}: not an IWAD or PWAD')
	}
	count := rd_i32(data, 4)
	offset := rd_i32(data, 8)
	if count < 0 || offset < 0 || i64(offset) + i64(count) * 16 > data.len {
		return error('${path}: corrupt lump directory')
	}
	mut lumps := []Lump{cap: count}
	for i in 0 .. count {
		at := offset + i * 16
		pos := rd_i32(data, at)
		size := rd_i32(data, at + 4)
		name := lump_name(data, at + 8)
		if pos < 0 || size < 0 || i64(pos) + i64(size) > data.len {
			return error('${path}: lump ${name} points outside the file')
		}
		lumps << Lump{
			name: name
			// The slice views the WAD buffer, so do not clone it per lump.
			data: unsafe { data[pos..pos + size] }
		}
	}
	return Wad{data, lumps}
}

// WadSet searches the IWAD first, then any -file PWADs, so later files override.
struct WadSet {
	paths   []string
	sources []Wad
}

fn open_wads(paths []string) !WadSet {
	mut sources := []Wad{cap: paths.len}
	for path in paths {
		sources << read_wad(path)!
	}
	return WadSet{paths, sources}
}

fn (set &WadSet) lump(name string) ?[]u8 {
	for i := set.sources.len - 1; i >= 0; i-- {
		lumps := set.sources[i].lumps
		for j := lumps.len - 1; j >= 0; j-- {
			if lumps[j].name == name {
				return lumps[j].data
			}
		}
	}
	return none
}

fn (set &WadSet) has(name string) bool {
	return set.lump(name) != none
}

fn (set &WadSet) text(name string) string {
	data := set.lump(name) or { return '' }
	return data.bytestr().trim('\x00').trim_space()
}

// MapLumps holds the raw lumps of one level.
struct MapLumps {
mut:
	vertexes []u8
	linedefs []u8
	sidedefs []u8
	sectors  []u8
	segs     []u8
	ssectors []u8
	nodes    []u8
}

fn (set &WadSet) map_lumps(name string) ?MapLumps {
	for i := set.sources.len - 1; i >= 0; i-- {
		wad := set.sources[i]
		mut marker := -1
		for j, lump in wad.lumps {
			if lump.name == name && lump.data.len == 0 {
				marker = j
			}
		}
		if marker < 0 {
			continue
		}
		mut map_lumps := MapLumps{}
		mut found := 0
		for k in marker + 1 .. wad.lumps.len {
			lump := wad.lumps[k]
			if lump.name !in map_lump_names {
				break
			}
			match lump.name {
				'VERTEXES' {
					map_lumps.vertexes = lump.data
					found++
				}
				'LINEDEFS' {
					map_lumps.linedefs = lump.data
					found++
				}
				'SIDEDEFS' {
					map_lumps.sidedefs = lump.data
					found++
				}
				'SECTORS' {
					map_lumps.sectors = lump.data
					found++
				}
				'SEGS' {
					map_lumps.segs = lump.data
					found++
				}
				'SSECTORS' {
					map_lumps.ssectors = lump.data
					found++
				}
				'NODES' {
					map_lumps.nodes = lump.data
					found++
				}
				else {}
			}
		}
		if found == 7 {
			return map_lumps
		}
	}
	return none
}

struct MapVertex {
	x f32
	y f32
}

struct MapSector {
	floor    f32
	ceil     f32
	floorpic string
	ceilpic  string
	light    int
}

struct MapSide {
	sector   int
	top      string
	bottom   string
	mid      string
	x_offset f32
	y_offset f32
}

struct MapLine {
	v1    int
	v2    int
	side0 int
	side1 int
	flags u16
}

struct MapSeg {
	v1      int
	v2      int
	linedef int
	side    int
}

struct MapNode {
	x      f32
	y      f32
	dx     f32
	dy     f32
	child0 int
	child1 int
}

struct MapPoint {
	x f32
	y f32
}

struct MapSubSector {
	first int
	count int
}

struct DoomMap {
mut:
	name       string
	vertexes   []MapVertex
	sectors    []MapSector
	sides      []MapSide
	lines      []MapLine
	segs       []MapSeg
	subsectors []MapSubSector
	nodes      []MapNode
	// polygons holds each subsector's convex outline, recovered from the BSP.
	polygons [][]MapPoint
}

fn parse_vertexes(data []u8) []MapVertex {
	mut out := []MapVertex{cap: data.len / 4}
	for at := 0; at + 4 <= data.len; at += 4 {
		out << MapVertex{f32(rd_i16(data, at)), f32(rd_i16(data, at + 2))}
	}
	return out
}

fn parse_sectors(data []u8) []MapSector {
	mut out := []MapSector{cap: data.len / 26}
	for at := 0; at + 26 <= data.len; at += 26 {
		out << MapSector{
			floor:    f32(rd_i16(data, at))
			ceil:     f32(rd_i16(data, at + 2))
			floorpic: lump_name(data, at + 4)
			ceilpic:  lump_name(data, at + 12)
			light:    int(rd_i16(data, at + 20))
		}
	}
	return out
}

fn parse_sides(data []u8) []MapSide {
	mut out := []MapSide{cap: data.len / 30}
	for at := 0; at + 30 <= data.len; at += 30 {
		out << MapSide{
			sector:   int(rd_u16(data, at + 28))
			top:      lump_name(data, at + 4)
			bottom:   lump_name(data, at + 12)
			mid:      lump_name(data, at + 20)
			x_offset: f32(rd_i16(data, at))
			y_offset: f32(rd_i16(data, at + 2))
		}
	}
	return out
}

fn side_index(data []u8, at int) int {
	value := int(rd_u16(data, at))
	return if value == 0xffff { -1 } else { value }
}

fn parse_lines(data []u8) []MapLine {
	mut out := []MapLine{cap: data.len / 14}
	for at := 0; at + 14 <= data.len; at += 14 {
		out << MapLine{
			v1:    int(rd_u16(data, at))
			v2:    int(rd_u16(data, at + 2))
			side0: side_index(data, at + 10)
			side1: side_index(data, at + 12)
			flags: rd_u16(data, at + 4)
		}
	}
	return out
}

fn parse_segs(data []u8) []MapSeg {
	mut out := []MapSeg{cap: data.len / 12}
	for at := 0; at + 12 <= data.len; at += 12 {
		out << MapSeg{
			v1:      int(rd_u16(data, at))
			v2:      int(rd_u16(data, at + 2))
			linedef: int(rd_u16(data, at + 6))
			side:    int(rd_u16(data, at + 8))
		}
	}
	return out
}

fn parse_nodes(data []u8) []MapNode {
	mut out := []MapNode{cap: data.len / 28}
	for at := 0; at + 28 <= data.len; at += 28 {
		out << MapNode{
			x:      f32(rd_i16(data, at))
			y:      f32(rd_i16(data, at + 2))
			dx:     f32(rd_i16(data, at + 4))
			dy:     f32(rd_i16(data, at + 6))
			child0: int(rd_u16(data, at + 24))
			child1: int(rd_u16(data, at + 26))
		}
	}
	return out
}

fn parse_subsectors(data []u8) []MapSubSector {
	mut out := []MapSubSector{cap: data.len / 4}
	for at := 0; at + 4 <= data.len; at += 4 {
		// numsegs comes first in the lump, then the index of the first seg.
		out << MapSubSector{
			first: int(rd_u16(data, at + 2))
			count: int(rd_u16(data, at))
		}
	}
	return out
}

fn load_map(set &WadSet, name string) !DoomMap {
	lumps := set.map_lumps(name) or { return error('map ${name} is missing from the WADs') }
	mut level := DoomMap{
		name:       name
		vertexes:   parse_vertexes(lumps.vertexes)
		sectors:    parse_sectors(lumps.sectors)
		sides:      parse_sides(lumps.sidedefs)
		lines:      parse_lines(lumps.linedefs)
		segs:       parse_segs(lumps.segs)
		subsectors: parse_subsectors(lumps.ssectors)
		nodes:      parse_nodes(lumps.nodes)
	}
	if level.vertexes.len == 0 || level.sectors.len == 0 || level.segs.len == 0
		|| level.subsectors.len == 0 {
		return error('map ${name} has no geometry')
	}
	level.polygons = build_subsector_polygons(&level)
	return level
}

// side_of is positive in front of the node's splitter and negative behind it.
fn side_of(node MapNode, point MapPoint) f32 {
	return (point.x - node.x) * node.dy - (point.y - node.y) * node.dx
}

// clip_half keeps the part of a convex polygon on one side of a splitter.
fn clip_half(poly []MapPoint, node MapNode, front bool) []MapPoint {
	mut out := []MapPoint{cap: poly.len + 1}
	if poly.len == 0 {
		return out
	}
	for i in 0 .. poly.len {
		a := poly[i]
		b := poly[(i + 1) % poly.len]
		da := side_of(node, a)
		db := side_of(node, b)
		inside_a := if front { da >= 0 } else { da <= 0 }
		inside_b := if front { db >= 0 } else { db <= 0 }
		if inside_a {
			out << a
		}
		if inside_a != inside_b && da != db {
			t := da / (da - db)
			out << MapPoint{a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t}
		}
	}
	return out
}

fn walk_bsp(level &DoomMap, index int, poly []MapPoint, mut polygons [][]MapPoint) {
	if poly.len < 3 {
		return
	}
	if index & 0x8000 != 0 {
		subsector := index & 0x7fff
		if subsector < polygons.len {
			polygons[subsector] = poly
		}
		return
	}
	if index < 0 || index >= level.nodes.len {
		return
	}
	node := level.nodes[index]
	front := clip_half(poly, node, true)
	back := clip_half(poly, node, false)
	walk_bsp(level, node.child0, front, mut polygons)
	walk_bsp(level, node.child1, back, mut polygons)
}

// build_subsector_polygons splits the map bounds along the BSP until every
// subsector owns a convex polygon, which is what floor and ceiling fans need.
fn build_subsector_polygons(level &DoomMap) [][]MapPoint {
	mut polygons := [][]MapPoint{len: level.subsectors.len}
	if level.nodes.len == 0 || level.subsectors.len == 0 {
		return polygons
	}
	mut low_x := f32(math.max_f32)
	mut low_y := f32(math.max_f32)
	mut high_x := f32(-math.max_f32)
	mut high_y := f32(-math.max_f32)
	for vertex in level.vertexes {
		low_x = math.min(low_x, vertex.x)
		low_y = math.min(low_y, vertex.y)
		high_x = math.max(high_x, vertex.x)
		high_y = math.max(high_y, vertex.y)
	}
	if low_x > high_x {
		return polygons
	}
	pad := f32(16)
	root := [MapPoint{low_x - pad, low_y - pad}, MapPoint{high_x + pad, low_y - pad},
		MapPoint{high_x + pad, high_y + pad}, MapPoint{low_x - pad, high_y + pad}]!
	walk_bsp(level, level.nodes.len - 1, root, mut polygons)
	return polygons
}

// sector_of returns the sector that owns a subsector, through its first seg.
fn (level &DoomMap) sector_of(subsector int) int {
	if subsector < 0 || subsector >= level.subsectors.len {
		return -1
	}
	ss := level.subsectors[subsector]
	if ss.count == 0 || ss.first < 0 || ss.first >= level.segs.len {
		return -1
	}
	return level.sector_of_seg(level.segs[ss.first])
}

// sector_of_seg resolves the front or back sidedef of the seg's linedef.
fn (level &DoomMap) sector_of_seg(seg MapSeg) int {
	if seg.linedef < 0 || seg.linedef >= level.lines.len {
		return -1
	}
	line := level.lines[seg.linedef]
	side := if seg.side == 1 { line.side1 } else { line.side0 }
	if side < 0 || side >= level.sides.len {
		return -1
	}
	return level.sides[side].sector
}
