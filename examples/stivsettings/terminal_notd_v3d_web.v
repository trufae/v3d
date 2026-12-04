module stivsettings

import math
import time
import v3d.stiv

pub fn from_mode(mode stiv.Mode, depth stiv.ColorDepth) Settings {
	color := if mode in [.braille_mono, .ascii] {
		TerminalColor.monochrome
	} else if depth == .ansi256 {
		TerminalColor.ansi256
	} else {
		TerminalColor.truecolor
	}
	return Settings{
		ascii:            mode.is_ascii()
		color:            color
		allow_ansi256:    true
		background_color: mode !in [.braille_foreground, .ascii_color]
	}
}

pub fn (settings &Settings) mode() stiv.Mode {
	if settings.color == .monochrome {
		return if settings.ascii { .ascii } else { .braille_mono }
	}
	if settings.ascii {
		return if settings.background_color { .ascii_background } else { .ascii_color }
	}
	return if settings.background_color { .braille } else { .braille_foreground }
}

pub fn (settings &Settings) color_depth() stiv.ColorDepth {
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
