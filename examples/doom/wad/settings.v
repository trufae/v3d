module main

import term.ui as tui

const jump_supported = $if v3d_doom_no_jump ? { false } $else { true }

enum DoomSetting {
	lights
	shadows
	fog
	jump
}

const settings_rows = if jump_supported { 4 } else { 3 }

struct DoomSettings {
mut:
	lights  bool = true
	shadows bool = true
	fog     bool = true
	jump    bool
}

fn (settings &DoomSettings) line(row int) string {
	label, enabled := match unsafe { DoomSetting(row) } {
		.lights { 'Dynamic lighting', settings.lights }
		.shadows { 'Cast shadows', settings.shadows }
		.fog { 'Distance fog', settings.fog }
		.jump { 'Space jump', settings.jump }
	}
	value := if row == int(DoomSetting.shadows) && !settings.lights {
		'Needs lighting'
	} else if enabled {
		'On'
	} else {
		'Off'
	}
	return '${row + 1}  ${label}  [${value}]'
}

fn (mut settings DoomSettings) toggle(row int) {
	match unsafe { DoomSetting(row) } {
		.lights { settings.lights = !settings.lights }
		.shadows { settings.shadows = !settings.shadows }
		.fog { settings.fog = !settings.fog }
		.jump {
			$if !v3d_doom_no_jump ? {
				settings.jump = !settings.jump
			}
		}
	}
}

struct DoomMenu {
mut:
	open      bool
	paused    bool
	selection int
}

fn C.v3d_doom_can_pause() int

fn (mut menu DoomMenu) toggle() {
	menu.open = !menu.open
	if !menu.open {
		if menu.paused {
			doom_clock.start()
			menu.paused = false
		}
	} else if C.v3d_doom_can_pause() != 0 {
		doom_clock.pause()
		menu.paused = true
	}
}

fn (mut menu DoomMenu) key(code tui.KeyCode) bool {
	match code {
		.up, .down {
			step := if code == .up { settings_rows - 1 } else { 1 }
			menu.selection = (menu.selection + step) % settings_rows
		}
		.enter, .space, .left, .right, .f { return true }
		else {
			row := int(code) - int(tui.KeyCode._1)
			if row >= 0 && row < settings_rows {
				menu.selection = row
				return true
			}
		}
	}
	return false
}
