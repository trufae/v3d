module v3d

import math
import sync.stdatomic

const tile_size = 32
const max_tile_jobs = 16384
const max_tile_refs = 65536

// set_workers includes the calling thread. One (the default) bypasses binning.
// Immediate draws stay serial. Scene shaders must all opt in via Material.shader_thread_safe.
pub fn (mut f Frame) set_workers(count int) ! {
	if count < 1 || count > 64 { return error('expected 1 to 64 workers') }
	$if wasm32_emscripten {
		if count != 1 { return error('this web build supports one worker') }
	}
	f.workers = count
}

struct RasterJob {
	a        ScreenVertex
	b        ScreenVertex
	c        ScreenVertex
	area     f32
	tangents TangentFrame
	object   int
	triangle int
	left     int
	right    int
	top      int
	bottom   int
}

struct TileRef {
	job int
mut:
	next int = -1
}

struct TileBatch {
mut:
	enabled  bool
	object   int
	surfaces []Surface
	columns  int
	first    []int
	last     []int
	active   []int
	cursor   u64
	refs     []TileRef
	jobs     []RasterJob
}

fn (mut f Frame) start_tiles(objects int) {
	columns := (f.width + tile_size - 1) / tile_size
	count := columns * ((f.height + tile_size - 1) / tile_size)
	if count < 2 { return }
	if f.tiles.first.len != count {
		f.tiles.columns = columns
		f.tiles.first = []int{len: count, init: -1}
		f.tiles.last = []int{len: count}
	}
	f.tiles.surfaces = []Surface{len: objects}
	f.tiles.enabled = true
}

// Append in submission order so equal depths and blending match serial draws.
// Bound both job storage and tile references even for full-screen triangles.
fn (mut f Frame) queue_triangle(job RasterJob, context &RenderContext) {
	mut tiles := &f.tiles
	x0, x1 := job.left / tile_size, (job.right - 1) / tile_size + 1
	y0, y1 := job.top / tile_size, (job.bottom - 1) / tile_size + 1
	if tiles.jobs.len >= max_tile_jobs || tiles.refs.len + (x1 - x0) * (y1 - y0) > max_tile_refs {
		f.flush_tiles(context)
	}
	index := tiles.jobs.len
	tiles.jobs << job
	for y in y0 .. y1 {
		for x in x0 .. x1 {
			tile := y * tiles.columns + x
			link := tiles.refs.len
			tiles.refs << TileRef{ job: index }
			if tiles.first[tile] < 0 {
				tiles.active << tile
				tiles.first[tile] = link
			} else {
				tiles.refs[tiles.last[tile]].next = link
			}
			tiles.last[tile] = link
		}
	}
}

fn (mut f Frame) flush_tiles(context &RenderContext) {
	if f.tiles.jobs.len == 0 { return }
	$if !wasm32_emscripten {
		f.tiles.cursor = 0
		count := math.min(f.workers, f.tiles.active.len)
		mut workers := []thread u64{cap: count - 1}
		for _ in 1 .. count {
			workers << spawn raster_worker(f, context)
		}
		mut shaded := raster_worker(f, context)
		for worker in workers {
			shaded += worker.wait()
		}
		f.stats.shaded_pixels += shaded
	}
	for tile in f.tiles.active { f.tiles.first[tile] = -1 }
	f.tiles.active.clear()
	f.tiles.jobs.clear()
	f.tiles.refs.clear()
}

// Each worker gets its own counters and a disjoint set of tiles. The array
// headers refer to fixed-size frame storage until every worker has joined.
fn raster_worker(f &Frame, context &RenderContext) u64 {
	mut target := Frame{
		view:          f.view
		width:         f.width
		height:        f.height
		collect_stats: f.collect_stats
		colors:        f.colors
		depths:        f.depths
		mirror_mask:   f.mirror_mask
		ids:           f.ids
		triangles:     f.triangles
	}
	tiles := &f.tiles
	// A tile full of shadow rays can take far longer than its neighbors.
	// Claim whole tiles on demand, leaving submission order inside each intact.
	for {
		index := int(stdatomic.fetch_add_u64(&tiles.cursor, 1))
		if index >= tiles.active.len { break }
		tile := tiles.active[index]
		left := (tile % tiles.columns) * tile_size
		top := (tile / tiles.columns) * tile_size
		for link := tiles.first[tile]; link >= 0; link = tiles.refs[link].next {
			job := &tiles.jobs[tiles.refs[link].job]
			target.raster_region(job.a, job.b, job.c, job.area, &tiles.surfaces[job.object],
				job.tangents, context, job.triangle, math.max(left, job.left),
				math.min(left + tile_size, job.right), math.max(top, job.top), math.min(top + tile_size, job.bottom))
		}
	}
	return target.stats.shaded_pixels
}
