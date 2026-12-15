module main

import math
import os
import strconv
import v3d
import v3d.font
import v3d.image

const fps = 30
const frames = 900
const usage = 'Play the radare2 animation in your terminal

  ./promo                 Play the 30-second loop in color ASCII
  ./promo blocks          Play with colored half blocks
  ./promo braille         Play with colored Braille dots
  ./promo --256 blocks    Use the ANSI 256-color palette

Choose a display mode
  ascii-color   ascii-bg      ascii        Color, background, or plain ASCII
  braille       fg            mono         Color, foreground, or plain Braille
  blocks        gray-blocks                Color or grayscale half blocks

While playing
  M or 8   Switch between ASCII, blocks, and Braille
  7        Toggle background color or grayscale blocks
  9        Cycle color depth
  Space    Pause or resume      Left/Right    Seek one second
  R        Restart              H             Hide or show controls
  Q / Esc  Quit

Optional exports
  ./promo --once [MODE] [N]          Print one terminal frame (default 142)
  ./promo frame N FILE.png           Save a still image
  ./promo sheet FILE.png SECONDS...  Save a contact sheet
  ./promo raw START END              Stream RGB24, excluding END

Frames run from 0 to 899 at 30 fps. Redirected playback prints one frame.'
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

fn index_of(s string, limit int) !int {
	n := strconv.atoi(s)!
	if n < 0 || n > limit { return error('expected 0 to ${limit}, got ${s}') }
	return n
}

fn save(f &v3d.Frame, path string) ! {
	mut out := image.Presenter{ path: path }
	f.present(mut out)!
}

fn run(args []string) ! {
	if args.len == 1 && args[0] in ['--help', '-h', 'help'] {
		println(usage.replace('./promo', os.args[0]))
		return
	}
	if args.len == 0 || args[0] !in ['frame', 'sheet', 'raw'] {
		play(args)!
		return
	}
	if args.len < 3 || (args[0] != 'sheet' && args.len != 3) {
		return error(usage.replace('./promo', os.args[0]))
	}
	w := index_of(os.getenv_opt('PW') or { '1920' }, 4096)!
	h := index_of(os.getenv_opt('PH') or { '1080' }, 4096)!
	mut p := movie(w, h)!
	match args[0] {
		'frame' {
			p.render(index_of(args[1], frames - 1)!)
			save(p.frame, args[2])!
		}
		'sheet' {
			rows := (args.len - 1) / 2
			mut sheet := v3d.new_frame(w * 2, h * rows)!
			for i, s in args[2..] {
				seconds := strconv.atof64(s)!
				if !math.is_finite(seconds) || seconds < 0 || seconds >= frames / fps {
					return error('seconds must be in [0, ${frames / fps})')
				}
				p.render(int(seconds * fps))
				tex := v3d.texture(w, h, p.frame.rgb())!
				sheet.overlay(tex, v3d.PixelRect{(i % 2) * w, (i / 2) * h, w, h}, v3d.OverlayOptions{})
			}
			save(sheet, args[1])!
		}
		'raw' {
			start, end := index_of(args[1], frames - 1)!, index_of(args[2], frames)!
			if start >= end { return error('empty frame range') }
			mut out := os.stdout()
			for i in start .. end {
				p.render(i)
				if out.write(p.frame.rgb())! != w * h * 3 { return error('short frame write') }
			}
		}
		else { return error(usage) }
	}
}

fn main() {
	run(os.args[1..]) or {
		eprintln(err)
		exit(1)
	}
}

fn (mut p Movie) render(index int) {
	p.captions.lines.clear()
	t := f32(index) / fps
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
