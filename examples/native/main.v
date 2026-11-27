module main

import examples.demo
import gg
import math
import os
import v3d
import v3d.ggframe

struct App {
mut:
	frame     v3d.Frame
	context   &gg.Context = unsafe { nil }
	window    ggframe.Presenter
	scene     v3d.Scene
	camera    v3d.Camera
	keys      map[int]bool
	redraw    Redraw
	playing   bool
	clip_time f64
}

fn main() {
	args := os.args[1..]
	if args.len == 1 && args[0] in ['-h', '--help'] {
		println(viewer_usage)
		return
	}
	filter := display_filter(args) or {
		eprintln(err)
		exit(2)
	}
	mut app := &App{
		frame:  v3d.new_frame(480, 320) or { panic(err) }
		window: ggframe.Presenter{ filter: filter }
		scene:  demo.scene() or { panic(err) }
		camera: demo.camera()
	}
	app.context = gg.new_context(
		width:         960
		height:        640
		create_window: true
		window_title:  viewer_title(filter)
		user_data:     app
		cleanup_fn:    cleanup
		update_fn:     update
		frame_fn:      draw
		event_fn:      event
		ui_mode:       true
		swap_interval: 2
	)
	app.context.run()
}

fn cleanup(mut app App) {
	app.window.release(mut app.context)
}

fn event(e &gg.Event, mut app App) {
	match e.typ {
		.key_down {
			match e.key_code {
				.escape { app.context.quit() }
				.space {
					if !e.key_repeat {
						app.playing = !app.playing
					}
				}
				.f {
					if !e.key_repeat {
						app.window.filter = if app.window.filter == .nearest {
							.linear
						} else {
							.nearest
						}
						gg.set_window_title(viewer_title(app.window.filter))
						app.redraw.window_dirty = true
					}
				}
				else { app.keys[int(e.key_code)] = true }
			}
		}
		.key_up { app.keys.delete(int(e.key_code)) }
		.iconified {
			app.redraw.hidden = true
			app.keys.clear()
		}
		.restored {
			app.redraw.hidden = false
			app.redraw.window_dirty = true
		}
		.resized, .focused { app.redraw.window_dirty = true }
		.unfocused { app.keys.clear() }
		else {}
	}
}

fn (app &App) axis(negative gg.KeyCode, positive gg.KeyCode) f32 {
	return f32(int(app.keys[int(positive)]) - int(app.keys[int(negative)]))
}

fn update(seconds f32, mut app App) {
	if app.advance(seconds) {
		app.context.refresh_ui()
	}
}

// advance returns whether motion needs another update after this one.
fn (mut app App) advance(seconds f32) bool {
	if app.redraw.hidden {
		return false
	}
	turn := app.axis(.a, .d)
	yaw := if turn != 0 { turn } else { app.axis(.left, .right) }
	tilt := app.axis(.k, .j)
	pitch := if tilt != 0 { tilt } else { app.axis(.down, .up) }
	strafe, rise, forward := app.axis(.q, .e), app.axis(.n, .p), app.axis(.s, .w)
	moving := strafe != 0 || rise != 0 || forward != 0
	if !app.playing && !moving && yaw == 0 && pitch == 0 {
		return false
	}
	dt := math.min(seconds, f32(0.05))
	if dt <= 0 {
		return true
	}
	before := app.camera
	app.camera.turn(yaw * 1.6 * dt, pitch * 1.6 * dt)
	if moving {
		// Project world up onto the camera basis so altitude keys work at any pitch.
		local := v3d.vec3(strafe, rise * app.camera.up().y, forward + rise * app.camera.forward().y)
		app.scene.move_camera(mut app.camera, local.scale(4 * dt / math.max(f32(1), local.length())),
			v3d.vec3(0.25, 0.25, 0.25))
	}
	if app.playing {
		app.clip_time += dt
		app.scene.animate(app.clip_time)
	}
	if app.playing || app.camera != before {
		app.redraw.scene_dirty = true
	}
	return true
}

fn draw(mut app App) {
	match app.redraw.next() {
		.skip { return }
		.present {}
		.render {
			app.frame.render(&app.scene, app.camera, v3d.PostProcess{}) or { panic(err) }
			app.frame.present(mut app.window) or { panic(err) }
		}
	}
	size := app.context.window_size()
	if size.width > 0 && size.height > 0 {
		app.context.begin()
		app.window.draw(mut app.context, gg.Rect{0, 0, size.width, size.height})
		app.context.end()
	}
}
