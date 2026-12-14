module main

import gg
import time
import v3d.ggframe

struct App {
mut:
	game       Game
	context    &gg.Context = unsafe { nil }
	presenter  ggframe.Presenter
	keys       map[gg.KeyCode]bool
	portals    bool = true
	hidden     bool
	submission Submission
	render_ms  f64
}

fn play() ! {
	mut app := &App{ game: new_game(render_width, render_height)! }
	app.context = gg.new_context(
		width:         960
		height:        660
		create_window: true
		window_title:  'Relay Drift'
		bg_color:      gg.rgb(9, 15, 19)
		user_data:     app
		cleanup_fn:    cleanup
		update_fn:     update
		frame_fn:      draw
		event_fn:      event
	)
	app.context.run()
}

fn cleanup(mut app App) {
	app.presenter.release(mut app.context)
}

fn event(e &gg.Event, mut app App) {
	match e.typ {
		.key_down {
			match e.key_code {
				.escape { app.context.quit() }
				.tab {
					if !e.key_repeat { app.portals = !app.portals }
				}
				.f {
					if !e.key_repeat { app.game.linear = !app.game.linear }
				}
				.r {
					if !e.key_repeat {
						app.game = new_game(render_width, render_height) or { panic(err) }
					}
				}
				else { app.keys[e.key_code] = true }
			}
		}
		.key_up { app.keys.delete(e.key_code) }
		.unfocused { app.keys.clear() }
		.iconified {
			app.hidden = true
			app.keys.clear()
		}
		.restored { app.hidden = false }
		else {}
	}
}

fn update(seconds f32, mut app App) {
	if app.hidden {
		return
	}
	strafe := f32(int(app.keys[.d]) - int(app.keys[.a]))
	forward := f32(int(app.keys[.w] || app.keys[.up]) - int(app.keys[.s] || app.keys[.down]))
	yaw := f32(int(app.keys[.right]) - int(app.keys[.left]))
	app.game.advance(strafe, forward, yaw, seconds)
}

fn draw(mut app App) {
	if app.hidden {
		return
	}
	size := app.context.window_size()
	if size.width <= 0 || size.height <= 64 {
		return
	}
	timer := time.new_stopwatch()
	app.submission = app.game.render(app.portals) or { panic(err) }
	ms := f64(timer.elapsed()) / time.millisecond
	app.render_ms = if app.render_ms == 0 { ms } else { app.render_ms * 0.9 + ms * 0.1 }
	app.game.frame.present(mut app.presenter) or { panic(err) }

	view_height := size.height - 64
	app.context.begin()
	app.presenter.draw(mut app.context, gg.Rect{0, 0, size.width, view_height})
	if size.width >= 320 {
		app.draw_map(size.width - 106, 16)
	}
	app.draw_status(int(view_height), int(size.width))
	app.context.end()
}

fn (app &App) draw_map(x f32, y f32) {
	cell := f32(10)
	ctx := app.context
	ctx.draw_rect_filled(x - 5, y - 5, deck[0].len * cell + 10, deck.len * cell + 10,
		gg.rgba(7, 17, 22, 225))
	for room in app.game.level.rooms {
		color := if room.kind == `X` { gg.rgb(232, 153, 75) } else { gg.rgb(48, 77, 88) }
		ctx.draw_rect_filled(x + room.col * cell, y + room.row * cell, cell - 1, cell - 1, color)
	}
	for relay in app.game.level.relays {
		if !relay.collected {
			ctx.draw_circle_filled(x + relay.center.x / room_size * cell,
				y + relay.center.z / room_size * cell, 2.4, gg.rgb(87, 235, 199))
		}
	}
	pos := app.game.camera.position
	look := app.game.camera.forward()
	px, py := x + pos.x / room_size * cell, y + pos.z / room_size * cell
	ctx.draw_line(px, py, px + look.x * 7, py + look.z * 7, gg.white)
	ctx.draw_circle_filled(px, py, 2, gg.white)
}

fn (app &App) draw_status(y int, width int) {
	ctx := app.context
	level := &app.game.level
	message := if app.game.finished {
		'Deck clear. Press R to restart'
	} else if app.game.collected == level.relays.len {
		'Exit unlocked. Return to the orange room'
	} else {
		'Recover relays  ${app.game.collected}/${level.relays.len}'
	}
	ctx.draw_text(16, y + 6, message, gg.TextCfg{ size: 18, color: gg.rgb(147, 244, 211) })
	ctx.draw_text(16, y + 35, 'WASD move  ·  ← → turn  ·  Tab culling  ·  F filter',
		gg.TextCfg{ size: 14, color: gg.rgb(176, 195, 199) })
	if width >= 760 {
		mode := if app.portals { 'PORTALS' } else { 'FULL' }
		filter := if app.game.linear { 'BILINEAR' } else { 'NEAREST' }
		ctx.draw_text(width - 295, y + 6, '${mode}  /  ${filter}  /  ${app.render_ms:.2f} ms',
			gg.TextCfg{ size: 15, color: gg.rgb(176, 195, 199) })
		ctx.draw_text(width - 295, y + 35,
			'${app.submission.rooms}/${level.rooms.len} rooms   ${app.submission.triangles} triangles',
			gg.TextCfg{ size: 14, color: gg.rgb(176, 195, 199) })
	}
}
