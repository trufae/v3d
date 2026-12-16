#include "../../include/v3d.h"

const size_t *v3d_test_layout(size_t *count) {
    static const size_t layout[] = {
        sizeof(v3d_render_options_v2),
        offsetof(v3d_render_options_v2, exposure),
        offsetof(v3d_render_options_v2, bloom),
        offsetof(v3d_render_options_v2, reflections),
        offsetof(v3d_render_options_v2, bump_mapping),
        offsetof(v3d_render_options_v2, bilinear_textures),
        offsetof(v3d_render_options_v2, fog),
        offsetof(v3d_render_options_v2, shadows),
        offsetof(v3d_render_options_v2, depth_prepass),
        offsetof(v3d_render_options_v2, track_triangles),
        sizeof(v3d_transform_update), offsetof(v3d_transform_update, id),
        offsetof(v3d_transform_update, position), offsetof(v3d_transform_update, rotation),
        offsetof(v3d_transform_update, scale),
        sizeof(v3d_aabb), offsetof(v3d_aabb, min), offsetof(v3d_aabb, max),
        sizeof(v3d_collision), offsetof(v3d_collision, object_id), offsetof(v3d_collision, fraction),
        offsetof(v3d_collision, normal), offsetof(v3d_collision, started_inside),
        sizeof(v3d_keyframe), offsetof(v3d_keyframe, time), offsetof(v3d_keyframe, position),
        offsetof(v3d_keyframe, rotation), offsetof(v3d_keyframe, scale),
        sizeof(v3d_ray), offsetof(v3d_ray, origin), offsetof(v3d_ray, direction),
        sizeof(v3d_raycast_hit), offsetof(v3d_raycast_hit, object_id), offsetof(v3d_raycast_hit, triangle_index),
        offsetof(v3d_raycast_hit, distance), offsetof(v3d_raycast_hit, position), offsetof(v3d_raycast_hit, normal),
        offsetof(v3d_raycast_hit, u), offsetof(v3d_raycast_hit, v),
        sizeof(v3d_vec3), offsetof(v3d_vec3, x), offsetof(v3d_vec3, y), offsetof(v3d_vec3, z),
        sizeof(v3d_color), offsetof(v3d_color, r), offsetof(v3d_color, g), offsetof(v3d_color, b),
        sizeof(v3d_vertex), offsetof(v3d_vertex, position), offsetof(v3d_vertex, normal),
        offsetof(v3d_vertex, u), offsetof(v3d_vertex, v),
        sizeof(v3d_triangle), offsetof(v3d_triangle, a), offsetof(v3d_triangle, b), offsetof(v3d_triangle, c),
        sizeof(v3d_camera), offsetof(v3d_camera, position), offsetof(v3d_camera, target),
        offsetof(v3d_camera, up), offsetof(v3d_camera, fov), offsetof(v3d_camera, near_clip),
        offsetof(v3d_camera, far_clip), offsetof(v3d_camera, shift_y),
        sizeof(v3d_render_options), offsetof(v3d_render_options, exposure),
        offsetof(v3d_render_options, bloom), offsetof(v3d_render_options, shadows),
        offsetof(v3d_render_options, depth_prepass),
        sizeof(v3d_projection), offsetof(v3d_projection, x), offsetof(v3d_projection, y),
        offsetof(v3d_projection, depth),
        sizeof(v3d_hit), offsetof(v3d_hit, object_id), offsetof(v3d_hit, depth)
    };
    *count = sizeof(layout) / sizeof(layout[0]);
    return layout;
}
