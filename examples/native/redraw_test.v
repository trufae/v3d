module main

import examples.demo
import gg
import v3d

fn test_redraw_only_when_needed() {
	mut state := Redraw{}
	assert state.next() == .render
	for _ in 0 .. 60 {
		assert state.next() == .skip
	}
	state.window_dirty = true
	assert state.next() == .present
	assert state.next() == .skip
	state.scene_dirty = true
	state.window_dirty = true
	state.hidden = true
	assert state.next() == .skip
	state.hidden = false
	assert state.next() == .render
	assert state.next() == .skip
}

fn test_viewer_only_schedules_updates_while_moving() {
	mut app := App{ scene: demo.scene()!, camera: demo.camera() }
	assert app.redraw.next() == .render
	assert app.advance(1.0 / 30)
	assert app.clip_time > 0 && app.redraw.next() == .render
	app.redraw.hidden = true
	assert !app.advance(1.0 / 30)
	assert app.redraw.next() == .skip
	app.redraw.hidden = false
	event(&gg.Event{ typ: .key_down, key_code: .space }, mut app)
	paused_at := app.clip_time
	assert !app.advance(1.0 / 30)
	assert app.clip_time == paused_at && app.redraw.next() == .skip
	event(&gg.Event{ typ: .key_down, key_code: .a }, mut app)
	assert app.advance(1.0 / 30)
	assert app.redraw.next() == .render
	event(&gg.Event{ typ: .key_up, key_code: .a }, mut app)
	assert !app.advance(1.0 / 30)
	assert app.redraw.next() == .skip
}

fn test_camera_turn_strafe_and_altitude_keys() {
	camera := v3d.look_at(v3d.Vec3{}, v3d.vec3(0, 1, -1), v3d.Lens{})
	mut app := App{ camera: camera }
	for key in [gg.KeyCode.a, .d] {
		app.camera = camera
		event(&gg.Event{ typ: .key_down, key_code: key }, mut app)
		assert app.advance(0.05)
		x := app.camera.forward().x
		assert if key == .a { x < 0 } else { x > 0 }
		assert app.camera.position == camera.position
		event(&gg.Event{ typ: .key_up, key_code: key }, mut app)
	}
	directions := [v3d.vec3(-1, 0, 0), v3d.vec3(1, 0, 0), v3d.vec3(0, -1, 0), v3d.vec3(0, 1, 0),
		camera.forward(), camera.forward().scale(-1)]
	for i, key in [gg.KeyCode.q, .e, .n, .p, .w, .s] {
		app.camera = camera
		event(&gg.Event{ typ: .key_down, key_code: key }, mut app)
		assert app.advance(0.05)
		assert (app.camera.position - directions[i].scale(0.2)).length() < 1e-6
		assert app.camera.forward() == camera.forward()
		event(&gg.Event{ typ: .key_up, key_code: key }, mut app)
	}
}

fn test_j_and_k_tilt_in_place() {
	mut app := App{}
	for key in [gg.KeyCode.j, .k] {
		app.camera = v3d.Camera{}
		event(&gg.Event{ typ: .key_down, key_code: key }, mut app)
		assert app.advance(0.05)
		y := app.camera.forward().y
		assert if key == .j { y > 0 } else { y < 0 }
		assert app.camera.position == v3d.Vec3{}
		event(&gg.Event{ typ: .key_up, key_code: key }, mut app)
	}
}

fn test_filter_toggle_only_repaints() {
	mut app := App{}
	assert app.window.filter == .nearest
	assert app.redraw.next() == .render
	event(&gg.Event{ typ: .key_down, key_code: .f }, mut app)
	assert app.window.filter == .linear
	assert app.redraw.next() == .present
	event(&gg.Event{ typ: .key_down, key_code: .f, key_repeat: true }, mut app)
	assert app.window.filter == .linear
	assert app.redraw.next() == .skip
	event(&gg.Event{ typ: .key_down, key_code: .f }, mut app)
	assert app.window.filter == .nearest
	assert app.redraw.next() == .present
}

fn test_startup_filter() {
	assert display_filter([])! == .nearest
	assert display_filter(['--filter', 'nearest'])! == .nearest
	assert display_filter(['--filter', 'linear'])! == .linear
	if _ := display_filter(['--filter', 'invalid']) {
		panic('accepted unknown display filter')
	}
}
