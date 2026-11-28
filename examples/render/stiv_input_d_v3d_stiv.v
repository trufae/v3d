module main

import examples.termkeys
import term.ui as tui
import time

const stiv_movement_keys = [tui.KeyCode.w, .s, .q, .e, .n, .p, .a, .d, .j, .k, .up, .down, .left,
	.right]

fn stiv_init(data voidptr) {
	mut viewer := unsafe { &StivViewer(data) }
	viewer.input.start(mut viewer.terminal)
}

fn stiv_cleanup(data voidptr) {
	mut viewer := unsafe { &StivViewer(data) }
	termkeys.stop(mut viewer.terminal)
}

fn stiv_event(event &tui.Event, data voidptr) {
	mut viewer := unsafe { &StivViewer(data) }
	quit, presses := viewer.input.event(event, mut viewer.terminal)
	if quit {
		stiv_cleanup(data)
		exit(0)
	}
	now := time.sys_mono_now()
	for code in presses {
		viewer.key_down(code, now)
	}
}
