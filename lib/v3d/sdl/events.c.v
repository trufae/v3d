module sdl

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
	repeat   u8
	keysym   C.SDL_Keysym
}

@[typedef]
struct C.SDL_MouseMotionEvent {
	windowID u32
	state    u32
	xrel     int
	yrel     int
}

@[typedef]
struct C.SDL_MouseWheelEvent {
	windowID  u32
	x         int
	y         int
	direction u32
}

@[typedef]
struct C.SDL_ControllerButtonEvent {
	which  int
	button u8
}

@[typedef]
struct C.SDL_ControllerAxisEvent {
	which int
	axis  u8
	value i16
}

@[typedef]
struct C.SDL_ControllerDeviceEvent {
	which int
}

@[typedef]
union C.SDL_Event {
	type    u32
	window  C.SDL_WindowEvent
	key     C.SDL_KeyboardEvent
	motion  C.SDL_MouseMotionEvent
	wheel   C.SDL_MouseWheelEvent
	cbutton C.SDL_ControllerButtonEvent
	caxis   C.SDL_ControllerAxisEvent
	cdevice C.SDL_ControllerDeviceEvent
}

fn C.SDL_ClearError()
fn C.SDL_GetModState() int
fn C.SDL_PollEvent(event &C.SDL_Event) int
fn C.SDL_WaitEvent(event &C.SDL_Event) int
fn C.SDL_WaitEventTimeout(event &C.SDL_Event, timeout_ms int) int

pub enum EventKind {
	none
	quit
	redraw
	key_down
	key_up
	drag
	focus_lost
	minimized
	restored
	scroll
	controller_down
	controller_up
	controller_axis
	controller_added
	controller_removed
}

pub struct Event {
pub:
	kind     EventKind
	key      int // SDL_Keycode, for key events.
	repeated bool
	dx       int // Relative mouse drag or wheel motion.
	dy       int
	shift    bool
	button   int // SDL_GameControllerButton.
	axis     int // SDL_GameControllerAxis.
	value    int // Signed controller axis position.
	device   int // Device index when added, instance ID for other controller events.
}

// poll_event returns none when the queue is empty. Unrelated events are .none events.
pub fn (w &Window) poll_event() ?Event {
	mut event := C.SDL_Event{}
	if C.SDL_PollEvent(&event) == 0 {
		return none
	}
	return w.decode_event(&event)
}

// wait_event reads one SDL event on the video thread. A negative timeout waits
// indefinitely. A timeout or an unrelated event returns .none.
pub fn (w &Window) wait_event(timeout_ms int) !Event {
	if w.window == unsafe { nil } {
		return error('open a window before waiting for events')
	}
	mut event := C.SDL_Event{}
	C.SDL_ClearError()
	if timeout_ms < 0 {
		if C.SDL_WaitEvent(&event) == 0 {
			return sdl_error('wait for window event')
		}
	} else if C.SDL_WaitEventTimeout(&event, timeout_ms) == 0 {
		if unsafe { *C.SDL_GetError() != 0 } {
			return sdl_error('wait for window event')
		}
		return Event{}
	}
	return w.decode_event(&event)
}

fn (w &Window) decode_event(event &C.SDL_Event) Event {
	kind := unsafe { event.@type }
	window_id := C.SDL_GetWindowID(w.window)
	match kind {
		C.SDL_QUIT { return Event{ kind: .quit } }
		C.SDL_KEYDOWN, C.SDL_KEYUP {
			key := unsafe { event.key }
			if key.windowID == window_id {
				return Event{
					kind:     if kind == C.SDL_KEYDOWN { .key_down } else { .key_up }
					key:      key.keysym.sym
					repeated: key.repeat != 0
				}
			}
		}
		C.SDL_MOUSEMOTION {
			motion := unsafe { event.motion }
			if motion.windowID == window_id && motion.state & C.SDL_BUTTON_LMASK != 0 {
				return Event{ kind: .drag, dx: motion.xrel, dy: motion.yrel }
			}
		}
		C.SDL_MOUSEWHEEL {
			wheel := unsafe { event.wheel }
			if wheel.windowID == window_id {
				sign := if wheel.direction == C.SDL_MOUSEWHEEL_FLIPPED { -1 } else { 1 }
				return Event{
					kind:  .scroll
					dx:    wheel.x * sign
					dy:    wheel.y * sign
					shift: C.SDL_GetModState() & C.KMOD_SHIFT != 0
				}
			}
		}
		C.SDL_CONTROLLERBUTTONDOWN, C.SDL_CONTROLLERBUTTONUP {
			button := unsafe { event.cbutton }
			return Event{
				kind:   if kind == C.SDL_CONTROLLERBUTTONDOWN {
					.controller_down
				} else {
					.controller_up
				}
				button: int(button.button)
				device: button.which
			}
		}
		C.SDL_CONTROLLERAXISMOTION {
			axis := unsafe { event.caxis }
			return Event{
				kind:   .controller_axis
				device: axis.which
				axis:   int(axis.axis)
				value:  int(axis.value)
			}
		}
		C.SDL_CONTROLLERDEVICEADDED, C.SDL_CONTROLLERDEVICEREMOVED {
			device := unsafe { event.cdevice }
			return Event{
				kind:   if kind == C.SDL_CONTROLLERDEVICEADDED {
					.controller_added
				} else {
					.controller_removed
				}
				device: device.which
			}
		}
		C.SDL_WINDOWEVENT {
			window := unsafe { event.window }
			if window.windowID == window_id {
				return Event{
					kind: match window.event {
						C.SDL_WINDOWEVENT_CLOSE { .quit }
						C.SDL_WINDOWEVENT_EXPOSED, C.SDL_WINDOWEVENT_SIZE_CHANGED { .redraw }
						C.SDL_WINDOWEVENT_FOCUS_LOST { .focus_lost }
						C.SDL_WINDOWEVENT_MINIMIZED { .minimized }
						C.SDL_WINDOWEVENT_RESTORED { .restored }
						else { .none }
					}
				}
			}
		}
		else {}
	}
	return Event{}
}
