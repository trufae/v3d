module v3d

import math

const empty_depth = math.max_f32

pub struct Frame {
pub:
	width  int
	height int
mut:
	debug_lines   bool
	collect_stats bool
	stats         RenderStats
	started_ns    u64
	rays          RayScene
	bounds        []BoundsEntry
	frustum_culling bool = true
	backface_culling bool
	samples       int = 1
	target        &Frame = unsafe { nil }
	workers       int = 1
	tiles         TileBatch
	view          View
	planes        [6]Plane
	background    Color
	colors        []Color
	depths        []f32
	depth_prepass []f32
	mirror_mask   []bool // Visible planar reflectors in the depth prepass.
	ids           []u32
	triangles     []int
	pixels        []u8
	bloom         []Color
	scratch       []Color
	point_radius  f32 = -1
	point_weights [point_weight_count]f32
	mirror        &Frame = unsafe { nil }
}

// triangle_at returns the zero-based triangle index when tracking is enabled.
pub fn (f &Frame) triangle_at(x int, y int) ?int {
	if f.triangles.len == 0 || !f.contains(x, y) {
		return none
	}
	index := f.triangles[y * f.width + x]
	return if index > 0 { index - 1 } else { none }
}

pub fn new_frame(width int, height int) !Frame {
	if width < 1 || height < 1 || width > max_dimension || height > max_dimension {
		return error('frame dimensions must be between 1 and ${max_dimension}')
	}
	count := width * height
	view := make_view(Camera{}, width, height)!
	return Frame{
		width:  width
		height: height
		view:   view
		planes: view.planes()
		colors: []Color{len: count}
		depths: []f32{len: count, init: empty_depth}
		ids:    []u32{len: count}
		pixels: []u8{len: count * 3}
	}
}

pub fn (mut f Frame) resize(width int, height int) ! {
	if width != f.width || height != f.height || f.width == 0 {
		enabled, workers, samples := f.collect_stats, f.workers, f.samples
		frustum, backfaces := f.frustum_culling, f.backface_culling
		f = new_frame(width, height)!
		f.enable_stats(enabled)
		f.workers = workers
		f.samples = samples
		f.set_culling(frustum, backfaces)
	}
}

// begin sets the camera and clears color, depth and picking for the next frame.
pub fn (mut f Frame) begin(camera Camera, background Color) ! {
	if f.width == 0 {
		return error('create or resize the frame before drawing')
	}
	f.view = make_view(camera, f.width, f.height)!
	f.begin_stats()
	f.planes = f.view.planes()
	f.clear(background)
}

fn (mut f Frame) clear(background Color) {
	f.background = background
	for i in 0 .. f.colors.len {
		f.colors[i] = background
		f.depths[i] = empty_depth
		f.ids[i] = 0
	}
	for i in 0 .. f.triangles.len { f.triangles[i] = 0 }
}

// rgb returns a read-only view of packed, row-major RGB8 pixels after finish or render.
pub fn (f &Frame) rgb() []u8 {
	return f.pixels
}

// present calls a frontend chosen by the host at compile time.
pub fn (f &Frame) present[T](mut frontend T) ! {
	frontend.present(f)!
}

// project returns pixel coordinates relative to the top-left of the frame.
pub fn (f &Frame) project(point Vec3) ?Projection {
	p := f.view.transform(point)
	if !p.finite() || p.z < f.view.near || p.z > f.view.far || f.width == 0 {
		return none
	}
	return f.view.screen(p)
}

pub struct PixelHit {
pub:
	object_id u32 // Zero means the surface has no picking ID.
	depth     f32
}

pub fn (f &Frame) pick(x int, y int) ?PixelHit {
	if !f.contains(x, y) {
		return none
	}
	at := y * f.width + x
	if f.depths[at] == empty_depth {
		return none
	}
	return PixelHit{f.ids[at], f.depths[at]}
}

fn (f &Frame) contains(x int, y int) bool {
	return x >= 0 && x < f.width && y >= 0 && y < f.height
}

fn (mut f Frame) write_pixel(x int, y int, z f32, color Color, stroke Stroke) {
	if !f.contains(x, y) {
		return
	}
	at := y * f.width + x
	if z > f.depths[at] {
		return
	}
	if stroke.additive {
		f.colors[at] = f.colors[at] + color
		return
	}
	f.colors[at] = color
	if f.debug_lines { return }
	f.depths[at] = z
	f.ids[at] = stroke.object_id
	if f.triangles.len > 0 { f.triangles[at] = 0 }
}
