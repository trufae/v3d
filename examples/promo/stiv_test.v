module main

import examples.playback
import examples.stivsettings
import vit

fn test_terminal_modes_fit_the_same_viewport() {
	mut p := movie(320, 180)!
	area := vit.fit(320, 180, 79, 23)!
	for _, mode in stivsettings.modes {
		output := playback.snapshot(mut p, 142, area, mode, .ansi256)!
		assert output.count('\n') == area.rows
		assert output.contains('OPEN-SOURCE REVERSE ENGINEERING FRAMEWORK')
		if mode in [.blocks, .blocks_gray] {
			assert output.contains('▀')
			assert output.contains('\x1b[48;5;')
		} else if mode in [.braille_mono, .ascii] {
			assert !output.contains('\x1b')
		}
	}
}

fn test_ascii_captions_follow_the_shot_and_clear_on_seek() {
	mut p := movie(320, 180)!
	area := vit.fit(320, 180, 79, 23)!
	p.render_terminal(142, area)
	assert p.captions.lines.len == 1
	assert p.captions.lines[0].text == 'OPEN-SOURCE REVERSE ENGINEERING FRAMEWORK'
	p.render_terminal(390, area)
	assert p.captions.lines.len == 2
	assert p.captions.lines[1].text == 'PDF - PRINT DISASSEMBLY FUNCTION'
	mut screen := vit.Screen{}
	out := screen.update_viewport(p.frame.rgb(), p.frame.width, p.frame.height, area, .ascii_color, text: p.captions.lines)!
	assert out.contains('PRECISE ASSEMBLY DISASSEMBLY')
	assert out.contains('\x1b[38;2;')
	p.render_terminal(15, area)
	assert p.captions.lines.len == 0
}
