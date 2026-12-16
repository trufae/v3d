module v3d

import time

// RenderStats is a snapshot of work since the last successful begin.
// Triangle counts include mirror and depth passes. Timings are nanoseconds.
pub struct RenderStats {
pub mut:
	draw_calls             u64
	object_draws           u64
	submitted_triangles    u64
	clipped_triangles      u64
	rejected_triangles     u64
	rasterized_triangles   u64
	shaded_pixels          u64
	frame_ns               u64
	finish_ns              u64
}

// enable_stats resets the counters. Enable before begin or render.
pub fn (mut f Frame) enable_stats(enabled bool) {
	f.collect_stats = enabled
	f.stats = RenderStats{}
	f.started_ns = 0
}

pub fn (f &Frame) render_stats() RenderStats {
	return f.stats
}

fn (mut f Frame) begin_stats() {
	if f.collect_stats {
		f.stats = RenderStats{}
		f.started_ns = time.sys_mono_now()
	}
}

fn (f &Frame) finish_start() u64 {
	return if f.collect_stats { time.sys_mono_now() } else { u64(0) }
}

fn (mut f Frame) finish_stats(start u64) {
	if !f.collect_stats { return }
	end := time.sys_mono_now()
	f.stats.finish_ns = end - start
	if f.started_ns != 0 { f.stats.frame_ns = end - f.started_ns }
}
