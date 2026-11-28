module vui

import gg
import ui
import v3d
import v3d.ggframe

@[heap]
pub struct Presenter {
pub mut:
	filter gg.TextureFilter = .nearest
mut:
	texture ggframe.Presenter
}

// present stages the frame for the next V UI redraw.
pub fn (mut p Presenter) present(frame &v3d.Frame) ! {
	p.texture.present(frame)!
}

// present_rgb stages a packed RGB8 image for the next V UI redraw.
pub fn (mut p Presenter) present_rgb(rgb []u8, width int, height int) ! {
	p.texture.present_rgb(rgb, width, height)!
}

// canvas creates the widget for this presenter in a gg-backed V UI window.
pub fn (mut p Presenter) canvas(id string) &ui.Canvas {
	mut widget := ui.canvas(id: id, draw_fn: draw, clipping: true)
	widget.component = p
	return widget
}

fn draw(_ &gg.Context, widget &ui.Canvas) {
	mut presenter := unsafe { &Presenter(widget.component) }
	mut ctx := widget.ui.gg
	presenter.texture.filter = presenter.filter
	presenter.texture.draw(mut ctx, gg.Rect{widget.x, widget.y, widget.width, widget.height})
}
