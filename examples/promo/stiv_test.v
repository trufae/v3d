module main

import examples.stivsettings
import time
import v3d.stiv

fn test_terminal_modes_round_trip_and_fit_the_same_viewport() {
	mut p := movie(preview_width, preview_height)!
	area := preview_area(80, 24)!
	for name, mode in stivsettings.modes {
		opts := play_options(['stiv', '--once', '--256', name, '142'], true)!
		assert opts.mode == mode
		assert opts.still && opts.index == 142 && opts.depth == .ansi256
		settings := stivsettings.from_mode(mode, opts.depth)
		assert settings.mode_name() == name
		output := p.terminal_frame(opts, area)!
		assert output.count('\n') == area.rows
		assert output.contains('OPEN-SOURCE REVERSE ENGINEERING FRAMEWORK')
		if mode in [.blocks, .blocks_gray] {
			assert output.contains('▀')
			assert output.contains('\x1b[48;5;')
		} else if mode in [.braille_mono, .ascii] {
			assert !output.contains('\x1b')
		}
	}
	assert play_options(['blocks'], true)!.mode == .blocks
	assert play_options(['--mode', 'braille'], true)!.mode == .braille
	assert play_options(['--once', '900'], true) == none
	assert play_options(['invalid'], true) == none
	assert play_options(['fg', 'blocks'], true) == none
}

fn test_playback_tracks_real_time_and_loops_after_thirty_seconds() {
	second := u64(time.second)
	mut p := Playback{ started: second }
	assert p.index(second) == 0
	assert p.index(second + second / 2) == 15
	late := second + second / 2 + u64(5 * time.millisecond)
	wake := late + u64(p.wait_time(late))
	assert p.index(wake - 1) == 15
	assert p.index(wake) == 16
	assert p.index(31 * second - 1) == frames - 1
	assert p.index(31 * second) == 0
	p.control(.space, 33 * second)
	assert p.paused
	assert p.index(45 * second) == 60
	p.control(.left, 45 * second)
	assert p.index(46 * second) == 30
	p.control(.right, 46 * second)
	p.control(.space, 47 * second)
	assert p.index(48 * second) == 90
	p.control(.r, 48 * second)
	assert p.index(48 * second) == 0
	assert !p.paused
}

fn test_ascii_captions_follow_the_shot_and_clear_on_seek() {
	mut p := movie(preview_width, preview_height)!
	area := preview_area(80, 24)!
	p.render_terminal(142, area)
	assert p.captions.lines.len == 1
	assert p.captions.lines[0].text == 'OPEN-SOURCE REVERSE ENGINEERING FRAMEWORK'
	p.render_terminal(390, area)
	assert p.captions.lines.len == 2
	assert p.captions.lines[1].text == 'PDF - PRINT DISASSEMBLY FUNCTION'
	mut screen := stiv.Screen{}
	out := screen.update_frame(p.frame, area, .ascii_color, text: p.captions.lines)!
	assert out.contains('PRECISE ASSEMBLY DISASSEMBLY')
	assert out.contains('\x1b[38;2;')
	p.render_terminal(15, area)
	assert p.captions.lines.len == 0
}
