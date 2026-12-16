@[has_globals]
module v3d_c

enum ErrorCode {
	ok
	invalid_argument
	duplicate_id
	not_found
	render_error
}

__global (
	c_error_code ErrorCode
	c_error_message string
)

fn fail(code ErrorCode, message string) bool {
	c_error_code = code
	c_error_message = message
	return false
}

@[export: 'v3d_last_error_code']
fn last_error_code() i32 {
	return i32(c_error_code)
}

@[export: 'v3d_last_error']
fn last_error() &char {
	if c_error_message.len == 0 { return c'' }
	return unsafe { &char(c_error_message.str) }
}

@[export: 'v3d_clear_error']
fn clear_error() {
	c_error_code = .ok
	c_error_message = ''
}
