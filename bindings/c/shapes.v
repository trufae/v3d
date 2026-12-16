module v3d_c

import v3d

@[export: 'v3d_mesh_sphere']
fn mesh_sphere(radius f32, segments i32, stacks i32) &v3d.Mesh {
	mesh := v3d.sphere(radius, segments, stacks) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_capsule']
fn mesh_capsule(radius f32, height f32, segments i32, rings i32) &v3d.Mesh {
	mesh := v3d.capsule(radius, height, segments, rings) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_cylinder']
fn mesh_cylinder(radius f32, height f32, segments i32) &v3d.Mesh {
	mesh := v3d.cylinder(radius, height, segments) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_cone']
fn mesh_cone(radius f32, height f32, segments i32) &v3d.Mesh {
	mesh := v3d.cone(radius, height, segments) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_torus']
fn mesh_torus(major f32, minor f32, segments i32, sides i32) &v3d.Mesh {
	mesh := v3d.torus(major, minor, segments, sides) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_plane']
fn mesh_plane(width f32, depth f32) &v3d.Mesh {
	mesh := v3d.plane(width, depth) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_mesh(mesh)
}

@[export: 'v3d_mesh_grid']
fn mesh_grid(width f32, depth f32, columns i32, rows i32) &v3d.Mesh {
	mesh := v3d.grid(width, depth, columns, rows) or {
		fail(.invalid_argument, err.msg())
		return unsafe { nil }
	}
	return retain_mesh(mesh)
}
