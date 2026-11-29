module main

import term.ui as tui

// Set the window size to the handheld's display size for a windowed session.
// Fullscreen uses the current size of the SDL display.
const sdl_window_width = desktop_window_width
const sdl_window_height = desktop_window_height
const sdl_fullscreen = false

// The game renders at these dimensions before scaling to the window or display.
const sdl_frame_width = desktop_width
const sdl_frame_height = desktop_height

// Keep this in sync with the restart bindings shown on the HUD.
const sdl_restart_label = 'R/Y'

// SDL keycodes on the left, flight controls on the right. Several buttons
// may serve the same control. Remove an entry to unbind that button.
const sdl_flight_keys = {
	int(C.SDLK_w):        tui.KeyCode.w
	int(C.SDLK_k):        .k
	int(C.SDLK_s):        .s
	int(C.SDLK_j):        .j
	int(C.SDLK_a):        .a
	int(C.SDLK_d):        .d
	int(C.SDLK_h):        .h
	int(C.SDLK_l):        .l
	int(C.SDLK_UP):       .up
	int(C.SDLK_DOWN):     .down
	int(C.SDLK_LEFT):     .left
	int(C.SDLK_RIGHT):    .right
	int(C.SDLK_f):        .f
	int(C.SDLK_p):        .f
	int(C.SDLK_SPACE):    .space
	int(C.SDLK_EQUALS):   .equal
	int(C.SDLK_KP_PLUS):  .equal
	int(C.SDLK_MINUS):    .minus
	int(C.SDLK_KP_MINUS): .minus
	int(C.SDLK_r):        .r
	int(C.SDLK_COMMA):    .comma
	int(C.SDLK_ESCAPE):   .escape
	int(C.SDLK_q):        .q
	int(C.SDLK_0):        ._0
	int(C.SDLK_1):        ._1
	int(C.SDLK_2):        ._2
	int(C.SDLK_3):        ._3
	int(C.SDLK_4):        ._4
	int(C.SDLK_5):        ._5
	int(C.SDLK_6):        ._6
}

// SDL game-controller buttons use Xbox-style names.
const sdl_flight_buttons = {
	int(C.SDL_CONTROLLER_BUTTON_DPAD_UP):       tui.KeyCode.up
	int(C.SDL_CONTROLLER_BUTTON_DPAD_DOWN):     .down
	int(C.SDL_CONTROLLER_BUTTON_DPAD_LEFT):     .left
	int(C.SDL_CONTROLLER_BUTTON_DPAD_RIGHT):    .right
	int(C.SDL_CONTROLLER_BUTTON_A):             .f
	int(C.SDL_CONTROLLER_BUTTON_B):             .space
	int(C.SDL_CONTROLLER_BUTTON_X):             .minus
	int(C.SDL_CONTROLLER_BUTTON_Y):             .r
	int(C.SDL_CONTROLLER_BUTTON_LEFTSHOULDER):  .h
	int(C.SDL_CONTROLLER_BUTTON_RIGHTSHOULDER): .l
	int(C.SDL_CONTROLLER_BUTTON_RIGHTSTICK):    .equal
	int(C.SDL_CONTROLLER_BUTTON_START):         .comma
	int(C.SDL_CONTROLLER_BUTTON_BACK):          .q
}
