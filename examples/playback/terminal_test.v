module playback

import examples.stivsettings
import time

fn test_terminal_options() {
	c := Config{ frames: 900, mode: .ascii_color, poster: 142 }
	assert c.play_options([], false)! == PlayOptions{ mode: .ascii, still: true, index: 142 }
	assert c.play_options(['--256'], true)!.mode == .ascii_color
	short := Config{ frames: 240 }
	assert short.play_options(['--256'], true)!.mode == .blocks
	assert short.play_options(['--once'], true)!.index == 0
	assert short.play_options(['--once', '239'], true)!.index == 239
	assert short.play_options(['--once', '240'], true) == none
	for name, mode in stivsettings.modes {
		opts := c.play_options(['stiv', '--once', '--256', name, '142'], true)!
		assert opts.mode == mode
		assert opts.still && opts.index == 142 && opts.depth == .ansi256
		settings := stivsettings.from_mode(mode, opts.depth)
		assert settings.mode_name() == name
	}
	assert c.play_options(['blocks'], true)!.mode == .blocks
	assert c.play_options(['--mode', 'braille'], true)!.mode == .braille
	assert c.play_options(['--once', '900'], true) == none
	assert c.play_options(['invalid'], true) == none
	assert c.play_options(['fg', 'blocks'], true) == none
}

fn test_playback_tracks_real_time_and_loops_after_thirty_seconds() {
	second := u64(time.second)
	mut p := Playback{ frames: 900, started: second }
	assert p.index(second) == 0
	assert p.index(second + second / 2) == 15
	late := second + second / 2 + u64(5 * time.millisecond)
	wake := late + u64(p.wait_time(late))
	assert p.index(wake - 1) == 15
	assert p.index(wake) == 16
	assert p.index(31 * second - 1) == p.frames - 1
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
