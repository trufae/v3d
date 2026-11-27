module sdl

import v3d

#pkgconfig sdl2
#flag -DSDL_MAIN_HANDLED
#include <SDL.h>

@[typedef]
struct C.SDL_Window {}

@[typedef]
struct C.SDL_Renderer {}

@[typedef]
struct C.SDL_Texture {}

@[typedef]
struct C.SDL_WindowEvent {
	windowID u32
	event    u8
}

@[typedef]
struct C.SDL_Keysym {
	sym int
}

@[typedef]
struct C.SDL_KeyboardEvent {
	windowID u32
	keysym   C.SDL_Keysym
}

@[typedef]
union C.SDL_Event {
	type   u32
	window C.SDL_WindowEvent
	key    C.SDL_KeyboardEvent
}

fn C.SDL_SetMainReady()
fn C.SDL_InitSubSystem(flags u32) int
fn C.SDL_QuitSubSystem(flags u32)
fn C.SDL_GetError() &char
fn C.SDL_CreateWindow(title &char, x int, y int, width int, height int, flags u32) &C.SDL_Window
fn C.SDL_DestroyWindow(window &C.SDL_Window)
fn C.SDL_GetWindowID(window &C.SDL_Window) u32
fn C.SDL_CreateRenderer(window &C.SDL_Window, index int, flags u32) &C.SDL_Renderer
fn C.SDL_DestroyRenderer(renderer &C.SDL_Renderer)
fn C.SDL_CreateTexture(renderer &C.SDL_Renderer, format u32, access int, width int, height int) &C.SDL_Texture
fn C.SDL_DestroyTexture(texture &C.SDL_Texture)
fn C.SDL_UpdateTexture(texture &C.SDL_Texture, rect voidptr, pixels &u8, pitch int) int
fn C.SDL_RenderSetLogicalSize(renderer &C.SDL_Renderer, width int, height int) int
fn C.SDL_RenderClear(renderer &C.SDL_Renderer) int
fn C.SDL_RenderCopy(renderer &C.SDL_Renderer, texture &C.SDL_Texture, src voidptr, dst voidptr) int
fn C.SDL_RenderPresent(renderer &C.SDL_Renderer)
fn C.SDL_WaitEvent(event &C.SDL_Event) int

@[heap]
pub struct Window {
mut:
	window   &C.SDL_Window   = unsafe { nil }
	renderer &C.SDL_Renderer = unsafe { nil }
	texture  &C.SDL_Texture  = unsafe { nil }
	width    int
	height   int
}

// open creates a resizable SDL2 window. Call SDL video operations on the main thread.
pub fn open(title string, width int, height int) !&Window {
	C.SDL_SetMainReady()
	if C.SDL_InitSubSystem(C.SDL_INIT_VIDEO) != 0 {
		return sdl_error('initialize SDL video')
	}
	window := C.SDL_CreateWindow(title.str, C.SDL_WINDOWPOS_CENTERED, C.SDL_WINDOWPOS_CENTERED,
		width, height, C.SDL_WINDOW_RESIZABLE | C.SDL_WINDOW_ALLOW_HIGHDPI)
	if window == unsafe { nil } {
		err := sdl_error('create window')
		C.SDL_QuitSubSystem(C.SDL_INIT_VIDEO)
		return err
	}
	renderer := C.SDL_CreateRenderer(window, -1, 0)
	if renderer == unsafe { nil } {
		err := sdl_error('create renderer')
		C.SDL_DestroyWindow(window)
		C.SDL_QuitSubSystem(C.SDL_INIT_VIDEO)
		return err
	}
	return &Window{ window: window, renderer: renderer }
}

pub fn (mut w Window) close() {
	if w.window != unsafe { nil } {
		if w.texture != unsafe { nil } {
			C.SDL_DestroyTexture(w.texture)
			w.texture = unsafe { nil }
		}
		C.SDL_DestroyRenderer(w.renderer)
		C.SDL_DestroyWindow(w.window)
		C.SDL_QuitSubSystem(C.SDL_INIT_VIDEO)
		w.renderer = unsafe { nil }
		w.window = unsafe { nil }
	}
}

// present uploads the packed RGB8 pixels and displays them with the frame's aspect ratio.
pub fn (mut w Window) present(frame &v3d.Frame) ! {
	if w.window == unsafe { nil } || frame.width <= 0 || frame.height <= 0 {
		return error('open a window and create a frame before presenting')
	}
	rgb := frame.rgb()
	if frame.width != w.width || frame.height != w.height {
		texture := C.SDL_CreateTexture(w.renderer, C.SDL_PIXELFORMAT_RGB24,
			C.SDL_TEXTUREACCESS_STREAMING, frame.width, frame.height)
		if texture == unsafe { nil } {
			return sdl_error('create RGB texture')
		}
		if C.SDL_UpdateTexture(texture, unsafe { nil }, &rgb[0], frame.width * 3) != 0
			|| C.SDL_RenderSetLogicalSize(w.renderer, frame.width, frame.height) != 0 {
			err := sdl_error('set up frame texture')
			C.SDL_DestroyTexture(texture)
			return err
		}
		if w.texture != unsafe { nil } {
			C.SDL_DestroyTexture(w.texture)
		}
		w.texture = texture
		w.width, w.height = frame.width, frame.height
	} else if C.SDL_UpdateTexture(w.texture, unsafe { nil }, &rgb[0], frame.width * 3) != 0 {
		return sdl_error('update frame texture')
	}
	w.repaint()!
}

// repaint redraws the last uploaded frame, for example after a window resize.
pub fn (w &Window) repaint() ! {
	if w.texture == unsafe { nil } {
		return error('present a frame before repainting')
	}
	if C.SDL_RenderClear(w.renderer) != 0
		|| C.SDL_RenderCopy(w.renderer, w.texture, unsafe { nil }, unsafe { nil }) != 0 {
		return sdl_error('draw frame texture')
	}
	C.SDL_RenderPresent(w.renderer)
}

// wait_until_closed runs the event loop for a single-window viewer.
pub fn (w &Window) wait_until_closed() ! {
	if w.texture == unsafe { nil } {
		return error('present a frame before waiting for window events')
	}
	window_id := C.SDL_GetWindowID(w.window)
	mut event := C.SDL_Event{}
	for {
		if C.SDL_WaitEvent(&event) == 0 {
			return sdl_error('wait for window event')
		}
		match unsafe { event.@type } {
			C.SDL_QUIT { return }
			C.SDL_KEYDOWN {
				key := unsafe { event.key }
				if key.windowID == window_id && key.keysym.sym == C.SDLK_ESCAPE {
					return
				}
			}
			C.SDL_WINDOWEVENT {
				window := unsafe { event.window }
				if window.windowID == window_id {
					match window.event {
						C.SDL_WINDOWEVENT_CLOSE { return }
						C.SDL_WINDOWEVENT_EXPOSED, C.SDL_WINDOWEVENT_SIZE_CHANGED { w.repaint()! }
						else {}
					}
				}
			}
			else {}
		}
	}
}

fn sdl_error(action string) IError {
	return error('${action}: ${unsafe { cstring_to_vstring(C.SDL_GetError()) }}')
}
