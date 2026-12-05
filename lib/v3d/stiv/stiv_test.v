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

fn test_ansi256_braille_reuses_escape_sequences_for_equal_palette_colors() {
	mut rgb := []u8{}
	for _ in 0 .. 4 {
		rgb << [u8(255), 0, 0, 100, 100, 100, 250, 0, 0, 99, 99, 99]
	}
	assert render(rgb, 4, 4, .braille, color_depth: .ansi256)! == '\x1b[0m\x1b[38;5;196m\x1b[48;5;241m⡇⡇\x1b[0m\n'
}

fn test_ascii_averages_vertical_pairs_and_uses_last_row_twice() {
	rgb := [u8(0), 0, 0, 255, 255, 255, 0, 0, 0, 255, 255, 255, 255, 255, 255, 0, 0, 0]
	assert render(rgb, 2, 3, .ascii)! == ' #\n# \n'
	assert render(rgb, 1, 1, .ascii) == none
	assert render(rgb, 0, 3, .ascii) == none
}

fn test_half_blocks_use_top_and_bottom_pixels_or_grayscale() {
	rgb := [u8(255), 0, 0, 0, 0, 255, 0, 255, 0]
	cells := raster_cells(rgb, 1, 3, .blocks)!
	assert cells == [RasterCell{ glyph: `▀`, fg: u32(0xff0000), bg: u32(0x0000ff) },
		RasterCell{ glyph: ` `, fg: u32(0x00ff00), bg: u32(0x00ff00) }]
	gray := raster_cells(rgb, 1, 3, .blocks_gray)!
	assert gray[0] == RasterCell{ glyph: `▀`, fg: u32(0x4c4c4c), bg: u32(0x191919) }
	assert render(rgb[..6], 1, 2, .blocks, color_depth: .ansi256)! == '\x1b[0m\x1b[38;5;196m\x1b[48;5;21m▀\x1b[0m\n'
}

fn test_scaled_render_matches_nearest_neighbor_pixels_with_partial_cells() {
	colors := [[u8(250), 220, 200]!, [u8(10), 30, 50]!, [u8(40), 220, 80]!, [u8(180), 20, 210]!]
	mut source := []u8{}
	for color in colors {
		source << color[..]
	}
	mut expanded := []u8{}
	for row in [0, 0, 1, 1, 1] {
		for col in [0, 0, 1, 1, 1] {
			color := colors[row * 2 + col]
			expanded << color[..]
		}
	}
	for mode in [Mode.braille, .braille_foreground, .braille_mono, .ascii, .ascii_color,
		.ascii_background, .blocks, .blocks_gray] {
		for depth in [ColorDepth.truecolor, .ansi256] {
			expected := render(expanded, 5, 5, mode, color_depth: depth)!
			assert render_scaled(source, 2, 2, 5, 5, mode, color_depth: depth)! == expected
		}
	}
	assert render_scaled(source, 2, 2, 0, 5, .ascii) == none
}

fn test_ansi256_ascii_and_braille_support_foreground_only() {
	rgb := [u8(128), 128, 128]
	assert render(rgb, 1, 1, .ascii_color, color_depth: .ansi256)! == '\x1b[0m\x1b[38;5;244m:\x1b[0m\n'
	assert render(rgb, 1, 1, .ascii, color_depth: .ansi256)! == ':\n'
	assert render(rgb, 1, 1, .braille_foreground, color_depth: .ansi256)! == '\x1b[0m\x1b[38;5;244m⠁\x1b[0m\n'
}

fn test_color_ascii_draws_the_same_glyphs_as_monochrome_ascii() {
	rgb := [u8(0), 0, 0, 255, 0, 0, 0, 0, 0, 0, 0, 255]
	assert render(rgb, 2, 2, .ascii)! == ' ,\n'
	assert render(rgb, 2, 2, .ascii_color)! == '\x1b[0m \x1b[38;2;127;0;127m,\x1b[0m\n'
}

fn test_ascii_background_covers_blank_glyphs_and_toggles_off() {
	rgb := [u8(20), 10, 0, 255, 0, 0, 20, 10, 0, 0, 0, 255]
	mut screen := Screen{}
	background := screen.update(rgb, 2, 2, 2, 2, .ascii_background)!
	assert background == '\x1b[1;1H\x1b[38;2;20;10;0m\x1b[48;2;10;5;0m \x1b[38;2;127;0;127m\x1b[48;2;63;0;63m,\x1b[0m'
	assert screen.update(rgb, 2, 2, 2, 2, .ascii_color)! == '\x1b[1;1H \x1b[38;2;127;0;127m,\x1b[0m'
}

fn test_foreground_braille_draws_solid_color_without_setting_the_background() {
	mut rgb := []u8{}
	for _ in 0 .. 8 {
		rgb << [u8(180), 0, 0]
	}
	assert render(rgb, 2, 4, .braille_foreground)! == '\x1b[0m\x1b[38;2;180;0;0m⠅\x1b[0m\n'
	mut screen := Screen{}
	assert screen.update(rgb, 2, 4, 2, 4, .braille)!.contains('\x1b[48;2;180;0;0m')
	assert screen.update(rgb, 2, 4, 2, 4, .braille_foreground)! == '\x1b[1;1H\x1b[38;2;180;0;0m⠅\x1b[0m'
	assert screen.update(rgb, 2, 4, 2, 4, .braille_mono)! == '\x1b[1;1H⠀'
}

fn test_screen_updates_only_the_changed_cells_and_repaints_after_invalidation() {
	mut screen := Screen{}
	mut rgb := []u8{len: 4 * 4 * 3}
	assert screen.update(rgb, 4, 4, 4, 4, .ascii)! == '\x1b[1;1H    \x1b[2;1H    '
	assert screen.line_count() == 2
	assert screen.update(rgb, 4, 4, 4, 4, .ascii)! == ''
	for y in 2 .. 4 {
		for channel in 0 .. 3 {
			rgb[(y * 4 + 2) * 3 + channel] = 255
		}
	}
	assert screen.update(rgb, 4, 4, 4, 4, .ascii)! == '\x1b[2;3H#'
	screen.invalidate()
	assert screen.update(rgb, 4, 4, 4, 4, .ascii)! == '\x1b[1;1H    \x1b[2;1H  # '
}

fn test_color_screen_patch_sets_both_colors_at_the_start_of_a_span() {
	mut screen := Screen{}
	mut rgb := []u8{len: 4 * 4 * 3}
	screen.update(rgb, 4, 4, 4, 4, .braille)!
	rgb[6] = 255
	assert screen.update(rgb, 4, 4, 4, 4, .braille)! == '\x1b[1;2H\x1b[38;2;255;0;0m\x1b[48;2;0;0;0m⠁\x1b[0m'
	assert screen.update(rgb, 4, 4, 4, 4, .braille)! == ''
}

fn test_screen_repaints_when_color_depth_changes_and_caches_palette_indices() {
	mut screen := Screen{}
	rgb := [u8(128), 128, 128]
	mode := Mode.ascii_background
	assert screen.update_at(rgb, 1, 1, 1, 1, mode, 2)! == '\x1b[3;1H\x1b[38;2;128;128;128m\x1b[48;2;64;64;64m:\x1b[0m'
	assert screen.update_at(rgb, 1, 1, 1, 1, mode, 2, color_depth: .ansi256)! == '\x1b[3;1H\x1b[38;5;244m\x1b[48;5;238m:\x1b[0m'
	assert screen.update_at([u8(129), 129, 129], 1, 1, 1, 1, mode, 2, color_depth: .ansi256)! == ''
	assert screen.update_at([u8(255), 255, 255], 1, 1, 1, 1, mode, 2, color_depth: .ansi256)! == '\x1b[3;1H\x1b[38;5;231m\x1b[48;5;244m#\x1b[0m'
	assert screen.update_at(rgb, 1, 1, 1, 1, mode, 2)! == '\x1b[3;1H\x1b[38;2;128;128;128m\x1b[48;2;64;64;64m:\x1b[0m'
}

fn test_screen_coalesces_short_gaps_and_skips_long_gaps() {
	mut screen := Screen{}
	mut rgb := []u8{len: 20 * 3}
	screen.update(rgb, 20, 1, 20, 1, .ascii)!
	for x in [1, 3, 17] {
		for channel in 0 .. 3 {
			rgb[x * 3 + channel] = 255
		}
	}
	assert screen.update(rgb, 20, 1, 20, 1, .ascii)! == '\x1b[1;2H# #\x1b[1;18H#'
}
