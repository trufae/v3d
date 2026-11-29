module main

import term.ui as tui

// The handheld build uses the current display mode with a smaller 4:3 framebuffer.
$if v3d_handheld ? {
	const sdl_window_width = 640
	const sdl_window_height = 480
	const sdl_fullscreen = true
	const sdl_frame_width = 320
	const sdl_frame_height = 240
} $else {
	const sdl_window_width = desktop_window_width
	const sdl_window_height = desktop_window_height
	const sdl_fullscreen = false
	const sdl_frame_width = desktop_width
	const sdl_frame_height = desktop_height
}

// Keep this in sync with the restart bindings shown on the HUD.
const sdl_restart_label = 'R/Y'

// Stock-kernel mapping from the PlumOS Bubble PortMaster runtime.
// SDL's mapping file and environment can override this entry.
const sdl_bubble_mapping = '190000004b4800000111000000010000,retrogame_joypad,a:b1,b:b0,x:b2,y:b3,leftshoulder:b4,rightshoulder:b5,lefttrigger:b6,righttrigger:b7,back:b8,start:b9,guide:b17,leftstick:b11,rightstick:b12,dpup:b13,dpdown:b14,dpleft:b15,dpright:b16,leftx:a0,lefty:a1,rightx:a3,righty:a4,platform:Linux,'

// SDL keycodes on the left, flight controls on the right. Several buttons
// may serve the same control. Remove an entry to unbind that button.
const sdl_flight_keys = {
	int(C.SDLK_w):           tui.KeyCode.w
	int(C.SDLK_k):           .k
	int(C.SDLK_s):           .s
	int(C.SDLK_j):           .j
	int(C.SDLK_a):           .a
	int(C.SDLK_d):           .d
	int(C.SDLK_h):           .h
	int(C.SDLK_l):           .l
	int(C.SDLK_UP):          .up
	int(C.SDLK_DOWN):        .down
	int(C.SDLK_LEFT):        .left
	int(C.SDLK_RIGHT):       .right
	int(C.SDLK_f):           .f
	int(C.SDLK_p):           .f
	int(C.SDLK_SPACE):       .space
	int(C.SDLK_EQUALS):      .equal
	int(C.SDLK_KP_PLUS):     .equal
	int(C.SDLK_MINUS):       .minus
	int(C.SDLK_KP_MINUS):    .minus
	int(C.SDLK_r):           .r
	int(C.SDLK_COMMA):       .comma
	int(C.SDLK_RETURN):      .comma
	int(C.SDLK_KP_ENTER):    .comma
	int(C.SDLK_F1):          .comma
	int(C.SDLK_MENU):        .comma
	int(C.SDLK_APPLICATION): .comma
	int(C.SDLK_ESCAPE):      .escape
	int(C.SDLK_q):           .q
	int(C.SDLK_0):           ._0
	int(C.SDLK_1):           ._1
	int(C.SDLK_2):           ._2
	int(C.SDLK_3):           ._3
	int(C.SDLK_4):           ._4
	int(C.SDLK_5):           ._5
	int(C.SDLK_6):           ._6
}

// SDL game-controller buttons use the names from the active SDL mapping.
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
	int(C.SDL_CONTROLLER_BUTTON_GUIDE):         .comma
	int(C.SDL_CONTROLLER_BUTTON_BACK):          .escape
}
