module v3d_c

import v3d

struct CLimits {
	max_dimension i32
	max_point_radius i32
	max_line_radius i32
	max_subdivisions i32
	max_grid_cells i32
	max_capsule_rings i32
	min_ray_distance f32
}

@[export: 'v3d_get_limits']
fn get_limits() CLimits {
	return CLimits{
		max_dimension: v3d.max_dimension
		max_point_radius: v3d.max_point_radius
		max_line_radius: v3d.max_line_radius
		max_subdivisions: v3d.max_subdivisions
		max_grid_cells: v3d.max_grid_cells
		max_capsule_rings: v3d.max_capsule_rings
		min_ray_distance: v3d.min_ray_distance
	}
}
