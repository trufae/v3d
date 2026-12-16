module v3d

// set_supersampling selects samples per axis for complete renders only.
pub fn (mut f Frame) set_supersampling(factor int) ! {
	if factor < 1 || factor > 4 { return error('expected 1 to 4 samples per axis') }
	f.samples = factor
	if factor == 1 { f.target = unsafe { nil } }
}

fn (mut f Frame) prepare_target(width int, height int) ! {
	if isnil(f.target) { f.target = &Frame{} }
	f.target.resize(width, height)!
	f.target.set_culling(f.frustum_culling, f.backface_culling)
	f.target.workers = f.workers
	f.target.enable_stats(f.collect_stats)
}

fn (mut f Frame) draw_supersampled(scene &Scene, camera Camera, options RenderOptions) ! {
	n := f.samples
	f.prepare_target(f.width * n, f.height * n)!
	f.begin(camera, scene.background)!
	mut src := f.target
	src.begin(camera, scene.background)!
	src.draw_scene(scene, options)!
	if f.collect_stats { f.stats = src.stats }
	if options.track_triangles {
		if f.triangles.len != f.colors.len { f.triangles = []int{len: f.colors.len} }
	} else {
		f.triangles = []int{}
	}
	weight := f32(1) / (n * n)
	for y in 0 .. f.height {
		for x in 0 .. f.width {
			dst := y * f.width + x
			first := (y * src.width + x) * n
			mut best := first
			mut sum := Color{}
			for dy in 0 .. n {
				for dx in 0 .. n {
					i := first + dy * src.width + dx
					sum = sum + src.colors[i]
					if src.depths[i] < src.depths[best] { best = i }
				}
			}
			f.colors[dst] = sum.scale(weight)
			f.depths[dst] = src.depths[best]
			f.ids[dst] = src.ids[best]
			if options.track_triangles { f.triangles[dst] = src.triangles[best] }
		}
	}
}
