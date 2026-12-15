module main

import time
import v3d.stiv

fn test_playback_tracks_real_time_and_loops_after_thirty_seconds() {
	second := u64(time.second)
	mut p := Playback{ started: second }
	assert p.index(second) == 0
	assert p.index(second + second / 2) == 15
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
	p.render_ascii(142, area)
	assert p.captions.lines.len == 1
	assert p.captions.lines[0].text == 'OPEN-SOURCE REVERSE ENGINEERING FRAMEWORK'
	p.render_ascii(390, area)
	assert p.captions.lines.len == 2
	assert p.captions.lines[1].text == 'PDF - PRINT DISASSEMBLY FUNCTION'
	mut screen := stiv.Screen{}
	out := screen.update_frame(p.frame, area, .ascii_color, text: p.captions.lines)!
	assert out.contains('PRECISE ASSEMBLY DISASSEMBLY')
	assert out.contains('\x1b[38;2;')
	p.render_ascii(15, area)
	assert p.captions.lines.len == 0
}
