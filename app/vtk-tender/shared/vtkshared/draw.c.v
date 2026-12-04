module vtkshared

import math

@[typedef]
struct C.vtk_rect {
	x      i32
	y      i32
	width  i32
	height i32
}

fn C.vtk_screen_ascii(&C.vtk_screen) bool
fn C.vtk_screen_set_clip(&C.vtk_screen, C.vtk_rect) C.vtk_rect
fn C.vtk_screen_restore_clip(&C.vtk_screen, C.vtk_rect)
fn C.vtk_screen_put(&C.vtk_screen, i32, i32, u32, i32, i32, i32)
fn C.vtk_screen_text(&C.vtk_screen, i32, i32, &char, i32, i32, i32)
fn C.vtk_screen_fill(&C.vtk_screen, C.vtk_rect, u32, i32, i32)
fn C.vtk_color_rgb(i32, i32, i32) i32

pub const black = 0
pub const bright_white = 15
pub const bold = 1

pub struct Rect {
pub:
	x int
	y int
	w int
	h int
}

pub fn (r Rect) contains(x int, y int) bool {
	return x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h
}

fn rect_from_c(r C.vtk_rect) Rect {
	return Rect{int(r.x), int(r.y), int(r.width), int(r.height)}
}

fn (r Rect) to_c() C.vtk_rect {
	return C.vtk_rect{ x: i32(r.x), y: i32(r.y), width: i32(r.w), height: i32(r.h) }
}

pub struct Screen {
	handle &C.vtk_screen
pub:
	ascii bool
}

pub fn (mut s Screen) set_clip(rect Rect) Rect {
	return rect_from_c(C.vtk_screen_set_clip(s.handle, rect.to_c()))
}

pub fn (mut s Screen) restore_clip(rect Rect) {
	C.vtk_screen_restore_clip(s.handle, rect.to_c())
}

pub fn (mut s Screen) put(x int, y int, glyph rune, fg int, bg int, attr int) {
	C.vtk_screen_put(s.handle, i32(x), i32(y), u32(glyph), i32(fg), i32(bg), i32(attr))
}

pub fn (mut s Screen) text(x int, y int, text string, fg int, bg int, attr int) {
	C.vtk_screen_text(s.handle, i32(x), i32(y), &char(text.str), i32(fg), i32(bg), i32(attr))
}

pub fn (mut s Screen) fill(rect Rect, glyph rune, fg int, bg int) {
	C.vtk_screen_fill(s.handle, rect.to_c(), u32(glyph), i32(fg), i32(bg))
}

pub fn color_rgb(red int, green int, blue int) int {
	return int(C.vtk_color_rgb(i32(red), i32(green), i32(blue)))
}

pub fn clamp(value int, low int, high int) int {
	return math.max(low, math.min(value, high))
}
