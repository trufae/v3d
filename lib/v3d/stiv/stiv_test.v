module stiv

fn test_braille_dot_order_and_partial_cells() {
	for i, expected in ['⠁', '⠈', '⠂', '⠐', '⠄', '⠠', '⡀', '⢀'] {
		mut rgb := []u8{len: 24}
		rgb[i * 3 + 1] = 255
		assert render(rgb, 2, 4, .braille_mono)! == expected + '\n'
	}
	assert render([u8(255), 255, 255], 1, 1, .braille_mono)! == '⠁\n'
	assert render([u8(0), 0, 0], 1, 1, .braille_mono)! == '⠀\n'
}

fn test_color_braille_uses_two_colors_and_reuses_escape_sequences() {
	mut rgb := []u8{}
	for _ in 0 .. 4 {
		for _ in 0 .. 2 {
			rgb << [u8(220), 40, 20, 20, 40, 220]
		}
	}
	assert render(rgb, 4, 4, .braille)! == '\x1b[0m\x1b[38;2;220;40;20m\x1b[48;2;20;40;220m⡇⡇\x1b[0m\n'
}

fn test_ascii_averages_vertical_pairs_and_uses_last_row_twice() {
	rgb := [u8(0), 0, 0, 255, 255, 255, 0, 0, 0, 255, 255, 255, 255, 255, 255, 0, 0, 0]
	assert render(rgb, 2, 3, .ascii)! == ' #\n# \n'
	assert render(rgb, 1, 1, .ascii) == none
	assert render(rgb, 0, 3, .ascii) == none
}
