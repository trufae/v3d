module main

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

fn play(args []string) ! {
	flags := if args.len > 0 && args[0] == 'stiv' { args[1..] } else { args }
	mut mode := if os.getenv('NO_COLOR') != '' { stiv.Mode.ascii } else { stiv.Mode.ascii_color }
	mut depth := stiv.ColorDepth.truecolor
	mut still := os.is_atty(0) <= 0 || os.is_atty(1) <= 0 || os.getenv('TERM') == 'dumb'
	mut index := 142
	match flags[0] or { '' } {
		'' {}
		'--mono' { mode = .ascii }
		'--256' { depth = .ansi256 }
		'--once' {
			still = true
			if flags.len == 2 { index = index_of(flags[1], frames - 1)! }
		}
		else {
			return error('Unknown option "${flags[0]}". Run ${os.args[0]} --help for playback controls.')
		}
	}
	if flags.len > 1 && !(flags.len == 2 && flags[0] == '--once') {
		return error('Too many arguments. Run ${os.args[0]} --help for playback controls.')
	}
	mut viewer := &Player{
		movie: movie(preview_width, preview_height)!
		mode:  mode
		depth: depth
	}
	columns, rows := term.get_terminal_size()
	if still {
		area := preview_area(columns, rows)!
		viewer.movie.render_ascii(index, area)
		print(stiv.render_scaled(viewer.movie.frame.rgb(), preview_width, preview_height,
			area.columns, area.rows * 2, .ascii,
			text: viewer.movie.captions.lines
		)!)
		return
	}
	viewer.terminal = tui.init(
		user_data:        viewer
		init_fn:          player_start
		event_fn:         player_event
		frame_fn:         player_draw
		cleanup_fn:       player_stop
		frame_rate:       fps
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
	mode          stiv.Mode
	depth         stiv.ColorDepth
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
		if code in [.space, .h] && !v.keys.down(code, now) { continue }
		if code == .h {
			v.hide_controls = !v.hide_controls
		} else {
			v.clock.control(code, now)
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
	if columns < 2 || rows < 2 { return }
	resized := columns != v.columns || rows != v.rows
	index := v.clock.index(time.sys_mono_now())
	if !resized && index == v.last { return }
	if resized {
		v.columns, v.rows = columns, rows
		v.screen.invalidate()
	}
	area := preview_area(columns, rows)!
	v.movie.render_ascii(index, area)
	patch := v.screen.update_frame(v.movie.frame, area, v.mode,
		color_depth: v.depth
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
			line := 'radare2  0:${index / fps:02}/0:30  Q quit  Space ${action}  Left/Right seek  R restart  H hide'
			v.terminal.set_cursor_position(1 + math.max(0, (columns - line.len) / 2), rows)
			v.terminal.write(line[..math.min(columns - 1, line.len)])
		}
	}
	v.terminal.write('\x1b[?2026l')
	v.terminal.flush()
	v.last = index
}

fn (mut p Movie) render_ascii(index int, area stiv.Viewport) {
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
