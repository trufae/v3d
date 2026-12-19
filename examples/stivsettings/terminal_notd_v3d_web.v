module stivsettings

import math
import time
import vit

// Use the same command-line names in every STIV viewer.
pub const modes = terminal_modes()

fn terminal_modes() map[string]vit.Mode {
	mut result := {
		'braille':     vit.Mode.braille
		'fg':          vit.Mode.braille_foreground
		'mono':        vit.Mode.braille_mono
		'ascii':       vit.Mode.ascii
		'ascii-color': vit.Mode.ascii_color
		'ascii-bg':    vit.Mode.ascii_background
		'blocks':      vit.Mode.blocks
		'gray-blocks': vit.Mode.blocks_gray
	}
	// Older Vit checkouts predate the two-color mosaic rasterizer.
	if mosaic := vit.Mode.from('mosaic') {
		result['mosaic'] = mosaic
	}
	return result
}

pub fn (settings &Settings) mode_name() string {
	mode := settings.mode()
	for name, value in modes {
		if value == mode { return name }
	}
	return mode.str()
}

pub fn from_mode(mode vit.Mode, depth vit.ColorDepth) Settings {
	color := if mode in [.braille_mono, .ascii] {
		TerminalColor.monochrome
	} else if depth == .ansi256 {
		TerminalColor.ansi256
	} else {
		TerminalColor.truecolor
	}
	return Settings{
		glyphs:           match mode {
			.ascii, .ascii_color, .ascii_background { .ascii }
			.blocks, .blocks_gray { .blocks }
			else { if mode.str() == 'mosaic' { .mosaic } else { .braille } }
		}
		gray_blocks:      mode == .blocks_gray
		color:            color
		background_color: mode !in [.braille_foreground, .ascii_color]
	}
}

pub fn (settings &Settings) mode() vit.Mode {
	if settings.glyphs == .mosaic {
		return modes['mosaic'] or { vit.Mode.braille }
	}
	if settings.glyphs == .blocks {
		return if settings.gray_blocks { .blocks_gray } else { .blocks }
	}
	if settings.color == .monochrome {
		return if settings.glyphs == .ascii { .ascii } else { .braille_mono }
	}
	if settings.glyphs == .ascii {
		return if settings.background_color { .ascii_background } else { .ascii_color }
	}
	return if settings.background_color { .braille } else { .braille_foreground }
}

pub fn (settings &Settings) color_depth() vit.ColorDepth {
	return if settings.color == .ansi256 { .ansi256 } else { .truecolor }
}

pub fn (mut settings Settings) frame_due(now u64) bool {
	if settings.begin_frame(now) {
		return true
	}
	// Wake periodically to service input even at low frame rates.
	time.sleep(math.max(time.millisecond, math.min(settings.frame_wait(now), 10 * time.millisecond)))
	return false
}
