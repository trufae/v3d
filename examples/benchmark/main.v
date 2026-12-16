module main

import hash.crc32
import os
import time
import v3d

const workloads = ['geometry', 'offscreen', 'prepass', 'shadows', 'reflections', 'blend']
const warmups = 3

fn benchmark_scene(name string) !v3d.Scene {
	mut scene := v3d.Scene{
		background: v3d.color(0.06, 0.1, 0.16)
		lights: [v3d.Light{direction: v3d.vec3(1, 3, 2), intensity: 1.4}]
	}
	ground := v3d.plane(16, 14)!
	scene.add_object(v3d.Object{
		id: 1
		mesh: ground
		material: v3d.Material{
			color: v3d.color(0.5, 0.55, 0.6)
			reflection: v3d.Reflection{mode: .scene, strength: if name == 'reflections' { f32(0.6) } else { 0 }}
		}
	})!
	mesh := v3d.sphere(0.5, 12, 8)!
	for i in 0 .. 40 {
		scene.add_object(v3d.Object{
			id: u32(i + 2)
			mesh: mesh
			transform: v3d.Transform{position: v3d.vec3((f32(i % 8) - 3.5) * 1.3, 0.5, f32(i / 8 - 2) * 1.3)}
			material: v3d.Material{
				color: if i % 2 == 0 { v3d.rgb24(0x2357ab) } else { v3d.rgb24(0xfc751a) }
				opacity: if name == 'blend' && i % 3 == 0 { f32(0.45) } else { 1 }
			}
		})!
	}
	if name == 'offscreen' {
		// Keep the visible result unchanged while adding 13,440 offscreen triangles.
		for i in 0 .. 80 {
			scene.add_object(v3d.Object{
				id: u32(42 + i)
				mesh: mesh
				transform: v3d.Transform{position: v3d.vec3(50 + f32(i), 0.5, 0)}
			})!
		}
	}
	return scene
}

// Nearest-rank percentile of an already sorted, nonempty sample.
fn percentile(sorted []u64, percent int) u64 {
	return sorted[(sorted.len * percent + 99) / 100 - 1]
}

fn run_case(name string, frames int, workers int) ! {
	scene := benchmark_scene(name)!
	camera := v3d.look_at_checked(v3d.vec3(4, 4, 7), v3d.vec3(0, 0.5, 0), v3d.Lens{})!
	options := v3d.RenderOptions{shadows: name == 'shadows', depth_prepass: name == 'prepass'}
	mut frame := v3d.new_frame(320, 180)!
	frame.set_workers(workers)!
	for _ in 0 .. warmups {
		frame.render(&scene, camera, options)!
	}
	expected := frame.rgb().clone()
	mut samples := []u64{cap: frames}
	for _ in 0 .. frames {
		start := time.sys_mono_now()
		frame.render(&scene, camera, options)!
		samples << time.sys_mono_now() - start
		if frame.rgb() != expected { return error('unstable RGB output for ${name}') }
	}
	// Collect work counts separately so instrumentation does not bias the timings.
	frame.enable_stats(true)
	frame.render(&scene, camera, options)!
	if frame.rgb() != expected { return error('statistics changed RGB output for ${name}') }
	stats := frame.render_stats()
	samples.sort()
	println('${name},${frame.width},${frame.height},${frames},${percentile(samples, 50)},${percentile(samples, 95)},${stats.object_draws},${stats.submitted_triangles},${stats.rejected_triangles},${stats.shaded_pixels},${crc32.sum(expected).hex()}')
}

fn main() {
	frames := if os.args.len > 1 { os.args[1].int() } else { 30 }
	workers := if os.args.len > 2 { os.args[2].int() } else { 1 }
	if frames < 1 || frames > 10000 || os.args.len > 3 || workers < 1 || workers > 64 {
		eprintln('usage: v3d-bench [frames per workload, 1..10000] [workers, 1..64]')
		exit(1)
	}
	println('workload,width,height,frames,median_ns,p95_ns,object_draws,submitted_triangles,rejected_triangles,shaded_pixels,rgb_crc32')
	for name in workloads {
		run_case(name, frames, workers) or {
			eprintln(err)
			exit(1)
		}
	}
}
