module main

$if v3d_sdl ?|| v3d_vui ? {
	import examples.demo
	import math
	import time
	import v3d

	const desktop_controls = 'W/S move · Arrows or drag to look · Space jump · T animate · Esc quit'
	const desktop_fps = 30

	enum ViewerKey {
		none
		w
		s
		a
		d
		q
		e
		n
		p
		j
		k
		left
		right
		up
		down
		space
		t
	}

	struct DesktopViewer {
	mut:
		frame     v3d.Frame
		scene     v3d.Scene
		camera    v3d.Camera
		jump      demo.CameraJump
		keys      map[ViewerKey]bool
		taps      map[ViewerKey]bool
		clock     time.StopWatch
		clip_time f64
		playing   bool = true
		dirty     bool = true
		hidden    bool
	}

	fn desktop_viewer(seconds f64) !DesktopViewer {
		mut scene := demo.scene()!
		scene.animate(seconds)
		return DesktopViewer{
			frame:     v3d.new_frame(demo_width, demo_height)!
			scene:     scene
			camera:    demo.camera()
			clock:     time.new_stopwatch()
			clip_time: seconds
		}
	}

	fn (viewer &DesktopViewer) active() bool {
		return !viewer.hidden && (viewer.dirty || viewer.playing || viewer.jump.active()
			|| viewer.keys.len > 0 || viewer.taps.len > 0)
	}

	fn (mut viewer DesktopViewer) key_down(key ViewerKey, repeated bool) {
		if !viewer.active() {
			viewer.clock.restart()
		}
		match key {
			.none {}
			.space {
				if !repeated {
					viewer.jump.start()
				}
			}
			.t {
				if !repeated {
					viewer.playing = !viewer.playing
					viewer.clock.restart()
				}
			}
			else {
				if !viewer.keys[key] {
					viewer.taps[key] = true
				}
				viewer.keys[key] = true
			}
		}
	}

	fn (mut viewer DesktopViewer) clear_input() {
		viewer.keys.clear()
		viewer.taps.clear()
	}

	fn (mut viewer DesktopViewer) set_hidden(hidden bool) {
		viewer.hidden = hidden
		viewer.clear_input()
		viewer.clock.restart()
	}

	fn (mut viewer DesktopViewer) drag(dx f32, dy f32) {
		if dx != 0 || dy != 0 {
			viewer.camera.turn(dx * 0.005, -dy * 0.005)
			viewer.dirty = true
		}
	}

	fn (viewer &DesktopViewer) held(key ViewerKey) bool {
		return viewer.keys[key] || viewer.taps[key]
	}

	fn (mut viewer DesktopViewer) advance() {
		seconds := viewer.clock.elapsed().seconds()
		viewer.clock.restart()
		dt := f32(math.min(seconds, 0.05))
		yaw := int(viewer.held(.d) || viewer.held(.right)) - int(viewer.held(.a) || viewer.held(.left))
		pitch := int(viewer.held(.k) || viewer.held(.up)) - int(viewer.held(.j) || viewer.held(.down))
		strafe := int(viewer.held(.e)) - int(viewer.held(.q))
		rise := int(viewer.held(.p)) - int(viewer.held(.n))
		forward := int(viewer.held(.w)) - int(viewer.held(.s))
		viewer.taps.clear()
		before := viewer.camera
		demo.move_camera(&viewer.scene, mut viewer.camera, v3d.vec3(strafe, rise, forward), yaw,
			pitch, dt)
		viewer.jump.advance(&viewer.scene, mut viewer.camera, dt)
		if viewer.playing {
			viewer.clip_time += seconds
			viewer.scene.animate(viewer.clip_time)
		}
		viewer.dirty = viewer.dirty || viewer.playing || viewer.camera != before
	}

	fn (mut viewer DesktopViewer) present[T](mut output T) ! {
		if viewer.dirty {
			viewer.frame.render(&viewer.scene, viewer.camera, v3d.PostProcess{})!
			viewer.frame.present(mut output)!
			viewer.dirty = false
		}
	}
}
