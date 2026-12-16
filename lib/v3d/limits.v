module v3d

// Frame and Canvas dimensions are checked independently.
pub const max_dimension = 4096
pub const max_point_radius = 8
pub const max_line_radius = 5
pub const max_subdivisions = 4096
pub const max_grid_cells = 1048576
pub const max_capsule_rings = (max_subdivisions - 1) / 2
pub const min_ray_distance = f32(0.0001)

const point_stride = max_point_radius + 1
const point_weight_count = point_stride * point_stride
