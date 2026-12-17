module main

import examples.playback

const frames = 8 * playback.fps

fn main() {
	playback.run(movie, title: 'r2ai', frames: frames) or {
		eprintln(err)
		exit(1)
	}
}
