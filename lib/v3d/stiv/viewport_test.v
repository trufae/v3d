module stiv

import v3d

fn test_fit_preserves_aspect_in_tall_and_wide_terminals() {
	assert fit(320, 180, 96, 40)! == Viewport{0, 6, 96, 27}
	assert fit(320, 180, 120, 27)! == Viewport{12, 0, 96, 27}
	assert fit(320, 180, 1, 1)! == Viewport{0, 0, 1, 1}
	assert fit(320, 180, 0, 1) == none
}

fn test_viewport_offsets_and_text_are_part_of_the_screen_diff() {
	mut screen := Screen{}
	frame := v3d.new_frame(8, 4)!
	area := Viewport{2, 1, 4, 1}
	text := [Text{ column: 1, text: 'V3D' }]
	assert screen.update_frame(frame, area, .ascii, text: text)! == '\x1b[2;3H V3D'
	assert screen.update_frame(frame, area, .ascii, text: text)! == ''
	assert screen.update_frame(frame, area, .ascii)! == '\x1b[2;4H   '
	assert screen.update_frame(frame, Viewport{1, 1, 4, 1}, .ascii)! == '\x1b[2;2H    '
	assert screen.update_frame(frame, area, .braille_mono)! == '\x1b[2;3H⠀⠀⠀⠀'
	assert screen.update_frame(frame, Viewport{-1, 1, 4, 1}, .ascii) == none
}

fn test_text_clips_safely_and_respects_palette() {
	rgb := []u8{len: 12}
	text := [Text{ column: -1, text: 'ABC' }, Text{ column: 2, text: '\x1bDE' }]
	assert render(rgb, 4, 1, .ascii, text: text)! == 'BC?D\n'
	assert render_scaled(rgb, 4, 1, 1, 1, .ascii_color, text: text, color_depth: .ansi256)! == '\x1b[0m\x1b[38;5;231mB\x1b[0m\n'
	red := [Text{ text: 'R', foreground: 0xff0000 }]
	assert render(rgb, 4, 1, .blocks_gray, text: red)!.contains('\x1b[38;2;76;76;76m')
}
