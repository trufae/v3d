module vtkshared

@[typedef]
struct C.vtk_event {
	kind    i32
	key     i32
	ctrl    bool
	alt     bool
	shift   bool
	x       i32
	y       i32
	button  i32
	pressed bool
	motion  bool
}

fn C.vtk_app_wheel_delta(&C.vtk_app, &C.vtk_event) i32

pub enum Key {
	backspace = 127
	up        = 0x110000
	down
	left
	right
	home
	end
	page_up
	page_down
	insert
	delete
}

pub enum EventKind {
	key
	mouse
	paste
	resize
	focus_in
	focus_out
	pointer_shape
}

pub enum MouseButton {
	none
	left
	middle
	right
	wheel_up
	wheel_down
	wheel_left
	wheel_right
}

pub struct Event {
pub:
	kind    EventKind
	key     int
	ctrl    bool
	alt     bool
	shift   bool
	x       int
	y       int
	button  MouseButton
	pressed bool
	motion  bool
}

fn event_from_c(e &C.vtk_event) Event {
	return Event{
		kind:    EventKind.from(int(e.kind)) or { EventKind.key }
		key:     int(e.key)
		ctrl:    e.ctrl
		alt:     e.alt
		shift:   e.shift
		x:       int(e.x)
		y:       int(e.y)
		button:  MouseButton.from(int(e.button)) or { MouseButton.none }
		pressed: e.pressed
		motion:  e.motion
	}
}

pub fn (app &App) wheel_delta(event Event) int {
	input := C.vtk_event{
		kind:    i32(event.kind)
		button:  i32(event.button)
		pressed: event.pressed
		motion:  event.motion
	}
	return int(C.vtk_app_wheel_delta(app.handle, &input))
}
