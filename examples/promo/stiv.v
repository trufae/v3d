module main

import examples.stivsettings
import examples.termkeys
import math
import os
import term
import term.ui as tui
import time
import v3d.stiv

// Keep a 16:9 raster independent of the window so resize preserves the shot
// and its cached textures. Only the terminal cell grid needs to change.
const preview_width = 320
const preview_height = 180

struct PlayOptions {
mut:
	mode  stiv.Mode = .ascii_color
	depth stiv.ColorDepth
	still bool
	index int = 142
}

fn play_options(args []string, interactive bool) !PlayOptions {
	mut opts := PlayOptions{ still: !interactive }
	mut name := ''
	mut number := ''
	mut i := if args.len > 0 && args[0] == 'stiv' { 1 } else { 0 }
	for ; i < args.len; i++ {
		arg := args[i]
		match arg {
			'--256' { opts.depth = .ansi256 }
			'--once' { opts.still = true }
			else {
				if opts.still && arg.len > 0 && arg[0].is_digit() && number == '' {
					number = arg
					continue
				}
				if name != '' { return error('Choose one display mode. See ${os.args[0]} --help.') }
				if arg == '--mode' {
					i++
					name = args[i] or { return error('Expected a mode after --mode, e.g. blocks') }
				} else {
					name = if arg == '--mono' { 'ascii' } else { arg }
				}
			}
		}
	}
	if number != '' { opts.index = index_of(number, frames - 1)! }
	if name != '' {
		opts.mode = stivsettings.modes[name] or {
			return error('Unknown mode "${name}". Choose ${stivsettings.modes.keys().join(', ')}.')
		}
	} else if opts.depth != .ansi256 && (opts.still || os.getenv('NO_COLOR') != '') {
		opts.mode = .ascii
	}
	return opts
}

fn play(args []string) ! {
	opts := play_options(args, os.is_atty(0) > 0 && os.is_atty(1) > 0 && os.getenv('TERM') != 'dumb')!
	mut viewer := &Player{
		movie:    movie(preview_width, preview_height)!
		settings: stivsettings.from_mode(opts.mode, opts.depth)
	}
	columns, rows := term.get_terminal_size()
	if opts.still {
		area := preview_area(columns, rows)!
		print(viewer.movie.terminal_frame(opts, area)!)
		return
	}
	viewer.terminal = tui.init(
		user_data:        viewer
		init_fn:          player_start
		event_fn:         player_event
		frame_fn:         player_draw
		cleanup_fn:       player_stop
		// The player sleeps until the next movie frame so timer drift cannot accumulate.
		frame_rate:       1_000_000
		hide_cursor:      true
		capture_events:   true
		skip_init_checks: true
	)
	viewer.terminal.window_width, viewer.terminal.window_height = columns, rows
	viewer.terminal.run()!
}

fn preview_area(columns int, rows int) !stiv.Viewport {
	// Leave the right margin clear to prevent automatic line wrapping.
	return stiv.fit(preview_width, preview_height, math.max(1, columns - 1), math.max(1, rows - 1))
}

struct Playback {
mut:
	started u64
	offset  int
	paused  bool
}

// Use the clock as the source of truth even if a slow terminal drops frames.
fn (p &Playback) index(now u64) int {
	if p.paused { return p.offset }
	elapsed := (now - p.started) % (u64(time.second) * frames / fps)
	return (p.offset + int(elapsed * fps / u64(time.second))) % frames
}

// Sleep to an absolute frame boundary, compensating for time spent rendering
// and for late wakeups on earlier frames.
fn (p &Playback) wait_time(now u64) time.Duration {
	if p.paused { return time.second / fps }
	second := u64(time.second)
	phase := ((now - p.started) % second) * fps % second
	return time.Duration((second - phase + fps - 1) / fps)
}

fn (mut p Playback) control(code tui.KeyCode, now u64) {
	mut index := p.index(now)
	match code {
		.space { p.paused = !p.paused }
		.left { index = math.max(0, index - fps) }
		.right { index = math.min(frames - 1, index + fps) }
		.r {
			index = 0
			p.paused = false
		}
		else { return }
	}
	p.offset, p.started = index, now
}

struct Player {
mut:
	terminal      &tui.Context = unsafe { nil }
	keys          termkeys.Keys
	movie         Movie
	screen        stiv.Screen
	settings      stivsettings.Settings
	clock         Playback
	columns       int
	rows          int
	last          int = -1
	hide_controls bool
}

fn player_start(data voidptr) {
	mut v := unsafe { &Player(data) }
	v.keys.start(mut v.terminal)
	v.clock.started = time.sys_mono_now()
}

fn player_stop(data voidptr) {
	mut v := unsafe { &Player(data) }
	termkeys.stop(mut v.terminal)
}

fn player_event(event &tui.Event, data voidptr) {
	mut v := unsafe { &Player(data) }
	quit, presses := v.keys.event(event, mut v.terminal)
	if quit || .q in presses || .escape in presses {
		player_stop(data)
		exit(0)
	}
	now := time.sys_mono_now()
	for code in presses {
		if code in [.space, .h, .m, ._7, ._8, ._9] && !v.keys.down(code, now) { continue }
		match code {
			.h { v.hide_controls = !v.hide_controls }
			.m { v.settings.adjust(._8) }
			._7, ._8, ._9 { v.settings.adjust(code) }
			.space, .left, .right, .r { v.clock.control(code, now) }
			else { continue }
		}
		v.last = -1
	}
}

fn player_draw(data voidptr) {
	mut v := unsafe { &Player(data) }
	v.draw() or {
		player_stop(data)
		eprintln(err)
		exit(1)
	}
}

fn (mut v Player) draw() ! {
	columns, rows := v.terminal.window_width, v.terminal.window_height
	resized := columns != v.columns || rows != v.rows
	now := time.sys_mono_now()
	index := v.clock.index(now)
	if columns < 2 || rows < 2 || (!resized && index == v.last) {
		time.sleep(v.clock.wait_time(now))
		return
	}
	if resized {
		v.columns, v.rows = columns, rows
		v.screen.invalidate()
	}
	area := preview_area(columns, rows)!
	v.movie.render_terminal(index, area)
	patch := v.screen.update_frame(v.movie.frame, area, v.settings.mode(),
		color_depth: v.settings.color_depth()
		text:        v.movie.captions.lines
	)!
	v.terminal.write('\x1b[?2026h')
	if resized { v.terminal.write('\x1b[2J') }
	v.terminal.write(patch)
	if resized || v.last < 0 || index / fps != v.last / fps {
		v.terminal.set_cursor_position(1, rows)
		v.terminal.write('\x1b[K')
		if !v.hide_controls {
			action := if v.clock.paused { 'play' } else { 'pause' }
			title := if columns > 90 { 'radare2  ' } else { '' }
			line := '${title}0:${index / fps:02}/0:30  Q quit  M mode [${v.settings.mode_name()}]  Space ${action}  <- -> seek  R restart  H hide'
			v.terminal.set_cursor_position(1 + math.max(0, (columns - line.len) / 2), rows)
			v.terminal.write(line[..math.min(columns - 1, line.len)])
		}
	}
	v.terminal.write('\x1b[?2026l')
	v.terminal.flush()
	v.last = index
}

fn (mut p Movie) terminal_frame(opts PlayOptions, area stiv.Viewport) !string {
	p.render_terminal(opts.index, area)
	scale := opts.mode.cell_width()
	return stiv.render_scaled(p.frame.rgb(), p.frame.width, p.frame.height, area.columns * scale,
		area.rows * scale * 2, opts.mode,
		color_depth: opts.depth
		text:        p.captions.lines
	)
}

fn (mut p Movie) render_terminal(index int, area stiv.Viewport) {
	p.captions.columns, p.captions.rows = area.columns, area.rows
	p.render(index)
}

// Type the existing caption cues directly into STIV cells. Rasterized small
// print would otherwise be reduced to a handful of indistinct pixels.
struct TerminalCaptions {
mut:
	columns int
	rows    int
	lines   []stiv.Text
}

fn (mut overlay TerminalCaptions) add(text string, t f32, start f32, end f32, c Caption) {
	ascii := text.replace('—', '-').replace('·', '*')
	mut first := 0
	mut last := 0
	for i in 0 .. ascii.len {
		if t < start + c.stagger * i { break }
		if t > end + 0.125 + c.stagger * i * 0.5 { first++ }
		last++
	}
	if first >= last { return }
	x := int(c.x * overlay.columns / 1920) - if c.center { ascii.len / 2 } else { 0 }
	col := math.max(0, math.min(x, overlay.columns - ascii.len))
	mut row := int(c.y * overlay.rows / 1080)
	for line in overlay.lines {
		if row == line.row && col < line.column + line.text.len && col + ascii.len > line.column {
			row++
		}
	}
	if row >= overlay.rows { return }
	overlay.lines << stiv.Text{
		column:     col + first
		row:        row
		text:       ascii[first..last]
		foreground: pack(c.tint)
	}
}
