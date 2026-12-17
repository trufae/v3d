module main

import examples.playback
import math
import os
import v3d
import v3d.font

const orange = v3d.Color{1, 0.47, 0.08}
const hot = v3d.Color{1, 0.76, 0.32}
const white = u32(0xf4f4f4)

struct Movie {
	scale f32
mut:
	frame       v3d.Frame
	layer       v3d.Frame
	cam         v3d.Camera
	mono        font.Face
	bold        font.Face
	sans        font.Face
	display     font.Face
	textures    map[string]v3d.Texture
	keys        []Key
	particles   []Particle
	graph       Graph
	current_row int
	captions    TerminalCaptions
}

fn face(setting string, defaults []string) !font.Face {
	if path := os.getenv_opt(setting) { return font.load(path) }
	for path in defaults {
		if os.is_file(path) { return font.load(path) }
	}
	return error('set ${setting} to a TrueType font path')
}

fn movie(width int, height int) !Movie {
	mac := '/System/Library/Fonts/Supplemental/'
	linux := '/usr/share/fonts/truetype/'
	user := os.home_dir() + '/Library/Fonts/'
	mono := [linux + 'dejavu/DejaVuSansMono.ttf', user + 'IBMPlexMono-Regular.ttf',
		mac + 'Andale Mono.ttf', 'C:/Windows/Fonts/consola.ttf']
	sans := [linux + 'google-fonts/ofl/firasans/FiraSans-ExtraBold.ttf', mac + 'Arial Black.ttf',
		linux + 'dejavu/DejaVuSans-Bold.ttf', 'C:/Windows/Fonts/arialbd.ttf']
	mut bold := [linux + 'dejavu/DejaVuSansMono-Bold.ttf', user + 'IBMPlexMono-Medium.ttf',
		mac + 'Courier New Bold.ttf', 'C:/Windows/Fonts/consolab.ttf']
	bold << mono
	mut display := [linux + 'google-fonts/ofl/archivoblack/ArchivoBlack-Regular.ttf',
		'C:/Windows/Fonts/ariblk.ttf']
	display << sans
	return Movie{
		frame:   v3d.new_frame(width, height)!
		layer:   v3d.new_frame(math.max(width / 4, 1), math.max(height / 4, 1))!
		scale:   f32(width) / 1920
		mono:    face('PROMO_MONO', mono)!
		bold:    face('PROMO_BOLD', bold)!
		sans:    face('PROMO_SANS', sans)!
		display: face('PROMO_TITLE', display)!
		keys:    keyboard()
		graph:   graph()!
	}
}

fn main() {
	playback.run(movie,
		title:  'radare2'
		frames: 30 * playback.fps
		mode:   .ascii_color
		poster: 142
	) or {
		eprintln(err)
		exit(1)
	}
}

fn (mut p Movie) render(index int) {
	p.captions.lines.clear()
	t := f32(index) / playback.fps
	mut fx := match true {
		t < 2.85 { p.opening(t) }
		t < 5 { p.reveal(t) }
		t < 10 { p.terminal(t) }
		t < 15 { p.disassembly(t) }
		t < 20 { p.morph(t) }
		t < 25 { p.flow(t) }
		else { p.finale(t) }
	}
	p.finish(index, t, mut fx)
}
