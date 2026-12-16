module v3d_c

import v3d

@[export: 'v3d_mesh_with_normals']
fn mesh_normals(m &v3d.Mesh, smooth bool) &v3d.Mesh {
	if !owns_mesh(m) { return unsafe { nil } }
	return retain_mesh(m.with_normals(smooth))
}

@[export: 'v3d_mesh_reversed_winding']
fn mesh_reverse(m &v3d.Mesh) &v3d.Mesh {
	if !owns_mesh(m) { return unsafe { nil } }
	return retain_mesh(m.reversed_winding())
}

@[export: 'v3d_mesh_merge']
fn mesh_merge(a &v3d.Mesh, b &v3d.Mesh) &v3d.Mesh {
	if !owns_mesh(a) || !owns_mesh(b) { return unsafe { nil } }
	return retain_mesh(v3d.merge_meshes([*a, *b]))
}

@[export: 'v3d_mesh_transformed']
fn mesh_transform(m &v3d.Mesh, p v3d.Vec3, r v3d.Vec3, s v3d.Vec3) &v3d.Mesh {
	if !owns_mesh(m) { return unsafe { nil } }
	if !finite_vec(p) || !finite_vec(r) || !finite_vec(s) {
		return model_error('expected finite transform')
	}
	return retain_mesh(m.transformed(v3d.transform_xyz(p, r, s)))
}

@[export: 'v3d_mesh_bounds']
fn mesh_bounds(m &v3d.Mesh, mut out v3d.Aabb) bool {
	if !owns_mesh(m) { return false }
	if isnil(&out) { return fail(.invalid_argument, 'missing bounds output') }
	out = m.bounds() or { return fail(.not_found, 'mesh has no finite bounds') }
	return true
}

@[export: 'v3d_mesh_triangle_count']
fn mesh_count(m &v3d.Mesh) uint {
	if !owns_mesh(m) { return 0 }
	return uint(m.triangle_count())
}

@[export: 'v3d_mesh_triangle_at']
fn mesh_at(m &v3d.Mesh, i uint, mut out v3d.Triangle) bool {
	if !owns_mesh(m) { return false }
	if isnil(&out) || i >= uint(m.triangle_count()) {
		return fail(.invalid_argument, 'invalid triangle query')
	}
	out = m.triangle_at(int(i)) or { return false }
	return true
}
