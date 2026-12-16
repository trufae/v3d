#ifndef V3D_H
#define V3D_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Records are fixed within an ABI major. New options use new entry points.
   A runtime supports a client with the same major and an equal or older minor. */
#define V3D_ABI_MAJOR 1u
#define V3D_ABI_MINOR 5u
uint32_t v3d_abi_major(void);
uint32_t v3d_abi_minor(void);

/* Frame and grid sizes are checked. Point and line radii clamp in pixels. */
typedef struct v3d_limits {
    int32_t max_dimension, max_point_radius, max_line_radius;
    int32_t max_subdivisions, max_grid_cells, max_capsule_rings;
    float min_ray_distance;
} v3d_limits;
v3d_limits v3d_get_limits(void);

enum v3d_error {
    V3D_OK, V3D_INVALID_ARGUMENT, V3D_DUPLICATE_ID, V3D_NOT_FOUND, V3D_RENDER_ERROR,
    V3D_IO_ERROR
};
/* The latest failure persists until cleared or replaced. The string is borrowed. */
int32_t v3d_last_error_code(void);
const char *v3d_last_error(void);
void v3d_clear_error(void);

typedef struct v3d__Frame v3d_frame;
typedef struct v3d__Scene v3d_scene;

typedef struct v3d_vec3 { float x, y, z; } v3d_vec3;
typedef struct v3d_color { float r, g, b; } v3d_color; /* Linear RGB, including HDR. */

/* Linear RGB. Packed values use 0xRRGGBB. Byte output clamps and rounds
   each channel, mapping nonfinite inputs to zero. No tone or gamma mapping. */
v3d_color v3d_color_rgb(float r, float g, float b);
v3d_color v3d_color_rgb8(uint8_t r, uint8_t g, uint8_t b);
v3d_color v3d_color_rgb24(uint32_t packed);
bool v3d_color_to_rgb8(v3d_color color, uint8_t out[3]);
uint32_t v3d_color_to_rgb24(v3d_color color);

typedef struct v3d_vertex {
    v3d_vec3 position, normal;
    float u, v;
} v3d_vertex;

typedef struct v3d_triangle {
    v3d_vertex a, b, c;
} v3d_triangle;

typedef struct v3d_camera {
    v3d_vec3 position, target, up;
    float fov, near_clip, far_clip, shift_y;
} v3d_camera;

typedef struct v3d_render_options {
    float exposure, bloom;
    bool shadows, depth_prepass;
} v3d_render_options;

/* Zero exposure in this options record selects the default of 1.
   Use v3d_frame_finish(frame, 0, 0) for intentionally black output. */
v3d_render_options v3d_render_options_default(void);

typedef struct v3d_projection {
    float x, y, depth;
} v3d_projection;

typedef struct v3d_hit {
    uint32_t object_id;
    float depth;
} v3d_hit;

/* Single-threaded callers may use the implicit main-thread context.
   On each worker, create a context before any other call and free it before exit.
   New contexts become current. Only the creating thread may select or free them.
   Free releases owned handles and restores the most recently active context. */
typedef struct v3d_context v3d_context;
v3d_context *v3d_context_new(void);
bool v3d_context_make_current(v3d_context *context);
bool v3d_context_free(v3d_context *context);

/* Handle constructors return NULL on failure. Free accepts NULL. */
v3d_frame *v3d_frame_new(int32_t width, int32_t height);
void v3d_frame_free(v3d_frame *frame);
/* Worker count includes the caller (1..64, default 1). Synchronous.
   Immediate draws and scenes with shader callbacks stay on the caller. */
bool v3d_frame_set_workers(v3d_frame *frame, int32_t count);

/* Defaults to frustum on, backfaces off. Counterclockwise faces are front-facing. */
bool v3d_frame_set_culling(v3d_frame *frame, bool frustum, bool backfaces);

bool v3d_frame_resize(v3d_frame *frame, int32_t width, int32_t height);
int32_t v3d_frame_width(const v3d_frame *frame);
int32_t v3d_frame_height(const v3d_frame *frame);
/* Borrowed RGB8 after render or finish. Rows start at the top, stride = width * 3.
   Copy before drawing again, resizing or freeing the frame. */
const uint8_t *v3d_frame_rgb(const v3d_frame *frame);

enum v3d_pixel_format { V3D_RGB8 = 0, V3D_RGBA8 = 1, V3D_BGRA8 = 2 };
/* Caller-owned destination, top row first, opaque alpha. Length and stride
   are in bytes up to INT32_MAX. Zero stride packs rows. Padding is untouched.
   Copy includes overlays. Finish writes directly and leaves frame_rgb unchanged. */
bool v3d_frame_copy_pixels(const v3d_frame *frame, uint8_t *dst, size_t length,
                           size_t stride, int32_t format);
bool v3d_frame_finish_into(v3d_frame *frame, float exposure, float bloom, uint8_t *dst,
                           size_t length, size_t stride, int32_t format);

/* Vertical FOV in degrees. Defaults to 60 degrees, clipping at 0.2 and 20000. */
v3d_camera v3d_look_at(v3d_vec3 position, v3d_vec3 target);
/* Finite, distinct eye and target, nonzero up independent of the view direction.
   Camera operations reject invalid input with V3D_INVALID_ARGUMENT. */
bool v3d_camera_validate(const v3d_camera *camera);
bool v3d_frame_project(const v3d_frame *frame, v3d_vec3 point, v3d_projection *out);
bool v3d_frame_pick(const v3d_frame *frame, int32_t x, int32_t y, v3d_hit *out);

v3d_scene *v3d_scene_new(void);
void v3d_scene_free(v3d_scene *scene);
void v3d_scene_clear(v3d_scene *scene);
/* Visible objects in insertion order. Indices start at zero and shift on removal.
   object_id returns zero on error. A negative membership test is not an error. */
size_t v3d_scene_object_count(const v3d_scene *scene);
uint32_t v3d_scene_object_id(const v3d_scene *scene, size_t index);
bool v3d_scene_has_object(const v3d_scene *scene, uint32_t id);
void v3d_scene_set_background(v3d_scene *scene, v3d_color color);
void v3d_scene_set_ambient(v3d_scene *scene, v3d_color color);
void v3d_scene_set_fog(v3d_scene *scene, v3d_color color, float density);
void v3d_scene_clear_lights(v3d_scene *scene);
/* Direction points toward the light source. */
void v3d_scene_add_directional_light(v3d_scene *scene, v3d_vec3 direction,
                                     v3d_color color, float intensity);
void v3d_scene_add_point_light(v3d_scene *scene, v3d_vec3 position,
                               v3d_color color, float intensity, float range);

/* Object IDs must be unique and nonzero. Mesh and texture data are copied. */
bool v3d_scene_add_box(v3d_scene *scene, uint32_t id, v3d_vec3 size, v3d_color color);
bool v3d_scene_add_mesh(v3d_scene *scene, uint32_t id, const v3d_triangle *triangles,
                        size_t count, v3d_color color);
bool v3d_scene_remove(v3d_scene *scene, uint32_t id);
/* Scale along local axes, rotate around X, Y, Z in radians, then translate. */
bool v3d_scene_set_transform(v3d_scene *scene, uint32_t id, v3d_vec3 position,
                             v3d_vec3 rotation, v3d_vec3 scale);
bool v3d_scene_set_material(v3d_scene *scene, uint32_t id, v3d_color color,
                            bool unlit, float reflection);
bool v3d_scene_set_texture(v3d_scene *scene, uint32_t id, int32_t width, int32_t height,
                           const uint8_t *rgb, size_t length, bool bilinear);
bool v3d_scene_clear_texture(v3d_scene *scene, uint32_t id);

/* NULL options select exposure 1, bloom 0, shadows and depth prepass off. */
bool v3d_frame_render(v3d_frame *frame, const v3d_scene *scene,
                      const v3d_camera *camera, const v3d_render_options *options);

/* Complete rendering settings. Use the initializer or pass NULL for defaults.
   Exposure zero is literal here. Drawing alone ignores exposure and bloom. */
typedef struct v3d_render_options_v2 {
    float exposure, bloom;
    bool reflections, bump_mapping, bilinear_textures, fog;
    bool shadows, depth_prepass, track_triangles;
} v3d_render_options_v2;
v3d_render_options_v2 v3d_render_options_v2_default(void);
bool v3d_frame_render_v2(v3d_frame *frame, const v3d_scene *scene,
                         const v3d_camera *camera, const v3d_render_options_v2 *options);
bool v3d_frame_draw_scene_v2(v3d_frame *frame, const v3d_scene *scene,
                             const v3d_render_options_v2 *options);
/* Zero-based mesh triangle at a pixel. Requires track_triangles. */
bool v3d_frame_triangle_at(const v3d_frame *frame, int32_t x, int32_t y, uint32_t *out);

/* Immediate mode. Begin clears the frame. Width and radius are in pixels.
   Additive strokes preserve the previous depth and picking ID. */
bool v3d_frame_begin(v3d_frame *frame, const v3d_camera *camera, v3d_color background);
/* Draw without clearing or finishing. Exposure and bloom come from finish. */
bool v3d_frame_draw_scene(v3d_frame *frame, const v3d_scene *scene,
                          const v3d_render_options *options);

void v3d_frame_draw_triangle(v3d_frame *frame, v3d_vec3 a, v3d_vec3 b, v3d_vec3 c,
                             v3d_color color, uint32_t id);
void v3d_frame_draw_line(v3d_frame *frame, v3d_vec3 a, v3d_vec3 b, float width,
                         v3d_color color, uint32_t id, bool additive);
void v3d_frame_draw_point(v3d_frame *frame, v3d_vec3 point, float radius,
                          v3d_color color, uint32_t id, bool additive);
void v3d_frame_finish(v3d_frame *frame, float exposure, float bloom);

typedef struct v3d_transform_update {
    uint32_t id;
    v3d_vec3 position, rotation, scale;
} v3d_transform_update;

/* Replace scale without changing position or rotation. Read back the effective XYZ factors. */
bool v3d_scene_set_scale(v3d_scene *scene, uint32_t id, v3d_vec3 scale);
bool v3d_scene_set_uniform_scale(v3d_scene *scene, uint32_t id, float scale);
bool v3d_scene_get_transform(const v3d_scene *scene, uint32_t id, v3d_transform_update *out);

/* Applies in order. An unknown ID rejects the entire batch. */
bool v3d_scene_set_transforms(v3d_scene *scene, const v3d_transform_update *updates, size_t count);

/* Reusable resources. Uploads copy the input once. Free accepts NULL.
   Instances retain the geometry and texture, and snapshot the material. */
typedef struct v3d_mesh v3d_mesh;
typedef struct v3d_texture v3d_texture;
typedef struct v3d_material v3d_material;
/* Start with the default descriptor. Textures are borrowed during the call.
   Applying a descriptor replaces all previous settings on the object. */
typedef struct v3d_material_desc {
    v3d_color color;
    const v3d_texture *texture, *bump_texture;
    float reflection, alpha_test, opacity, bump_strength;
    bool unlit, bilinear, no_shadow, alpha_blend, blend_write_depth;
} v3d_material_desc;
v3d_material_desc v3d_material_desc_default(void);
v3d_material *v3d_material_create(const v3d_material_desc *desc);
bool v3d_scene_set_material_desc(v3d_scene *scene, uint32_t id, const v3d_material_desc *desc);

v3d_mesh *v3d_mesh_new(const v3d_triangle *triangles, size_t count);
v3d_mesh *v3d_mesh_box(v3d_vec3 size);
void v3d_mesh_free(v3d_mesh *mesh);
v3d_texture *v3d_texture_new(int32_t width, int32_t height, const uint8_t *rgb, size_t length);
void v3d_texture_free(v3d_texture *texture);
v3d_material *v3d_material_new(v3d_color color, bool unlit, float reflection);
void v3d_material_free(v3d_material *material);
/* Pass NULL texture to detach it. */
bool v3d_material_set_texture(v3d_material *material, const v3d_texture *texture, bool bilinear);
bool v3d_scene_add_instance(v3d_scene *scene, uint32_t id, const v3d_mesh *mesh,
                            const v3d_material *material);
bool v3d_scene_apply_material(v3d_scene *scene, uint32_t id, const v3d_material *material);

/* Alpha is a separate, tightly packed 8-bit coverage plane. */
v3d_texture *v3d_texture_alpha(int32_t width, int32_t height, const uint8_t *rgb,
                               size_t length, const uint8_t *alpha, size_t alpha_length);
/* Discard fragments below threshold in [0,1]. Zero disables cutouts. */
bool v3d_material_set_alpha_test(v3d_material *material, float threshold);

/* Local translation is right, up, forward. Relative angles are in radians. */
bool v3d_camera_move_local(v3d_camera *camera, v3d_vec3 delta);
bool v3d_camera_turn(v3d_camera *camera, float yaw, float pitch);
bool v3d_camera_bank(v3d_camera *camera, float roll);

typedef struct v3d_aabb { v3d_vec3 min, max; } v3d_aabb;
typedef struct v3d_collision {
    uint32_t object_id;
    float fraction;
    v3d_vec3 normal;
    bool started_inside;
} v3d_collision;

/* Colliders are opt-in. Pass local bounds or NULL to remove. Query returns world bounds. */
bool v3d_scene_set_collider(v3d_scene *scene, uint32_t id, const v3d_aabb *bounds);
bool v3d_scene_collision_bounds(const v3d_scene *scene, uint32_t id, v3d_aabb *out);
bool v3d_scene_sweep(const v3d_scene *scene, v3d_vec3 start, v3d_vec3 displacement,
                     v3d_vec3 half_extents, v3d_collision *out);
/* Returns true on contact. A clear path moves the camera and reports V3D_NOT_FOUND. */
bool v3d_scene_move_camera(const v3d_scene *scene, v3d_camera *camera, v3d_vec3 local_delta,
                           v3d_vec3 half_extents, v3d_collision *out);

typedef struct v3d_keyframe {
    double time;
    v3d_vec3 position, rotation, scale;
} v3d_keyframe;

/* Times in seconds, starting at zero. Pass NULL and 0 to detach a track. */
bool v3d_scene_set_animation(v3d_scene *scene, uint32_t id, const v3d_keyframe *keys,
                             size_t count, bool loop);
bool v3d_scene_animate(v3d_scene *scene, double seconds);

/* Counts are elements. Every three zero-based indices form one triangle. */
v3d_mesh *v3d_mesh_indexed(const v3d_vertex *vertices, size_t vertex_count,
                           const uint32_t *indices, size_t index_count);

v3d_mesh *v3d_mesh_sphere(float radius, int32_t segments, int32_t stacks);
v3d_mesh *v3d_mesh_capsule(float radius, float height, int32_t segments, int32_t rings);
v3d_mesh *v3d_mesh_cylinder(float radius, float height, int32_t segments);
v3d_mesh *v3d_mesh_cone(float radius, float height, int32_t segments);
v3d_mesh *v3d_mesh_torus(float major, float minor, int32_t segments, int32_t sides);
v3d_mesh *v3d_mesh_plane(float width, float depth);
v3d_mesh *v3d_mesh_grid(float width, float depth, int32_t columns, int32_t rows);

typedef struct v3d_ray { v3d_vec3 origin, direction; } v3d_ray;
typedef struct v3d_raycast_hit {
    uint32_t object_id, triangle_index;
    float distance;
    v3d_vec3 position, normal;
    float u, v;
} v3d_raycast_hit;

bool v3d_frame_unproject(const v3d_frame *frame, v3d_projection point, v3d_vec3 *out);
bool v3d_camera_ray(const v3d_camera *camera, int32_t width, int32_t height,
                     float x, float y, v3d_ray *out);
bool v3d_scene_raycast(const v3d_scene *scene, const v3d_ray *ray, float max_distance,
                        v3d_raycast_hit *out);

/* Enable texture alpha and source-over blending. Depth writes also update picking. */
bool v3d_material_set_blend(v3d_material *material, float opacity, bool write_depth);

/* Load geometry in local coordinates. glTF mesh and primitive indices are zero-based.
   Memory inputs are copied and must be self-contained. */
v3d_mesh *v3d_mesh_load_obj(const char *path);
v3d_mesh *v3d_mesh_parse_obj(const char *text);
v3d_mesh *v3d_mesh_load_gltf(const char *path, int32_t mesh, int32_t primitive);
v3d_mesh *v3d_mesh_parse_gltf(const uint8_t *data, size_t length, int32_t mesh, int32_t primitive);

enum v3d_reflection_mode {
    V3D_REFLECTION_ENVIRONMENT, V3D_REFLECTION_SCENE, V3D_REFLECTION_PLANAR
};
typedef struct v3d_mirror_plane { v3d_vec3 point, normal; } v3d_mirror_plane;
/* NULL clears the map or plane. The scene retains the texture data. */
bool v3d_scene_set_environment(v3d_scene *scene, const v3d_texture *texture);
bool v3d_scene_set_mirror(v3d_scene *scene, const v3d_mirror_plane *plane);
bool v3d_material_set_reflection(v3d_material *material, int32_t mode, float strength);

typedef struct v3d_frustum v3d_frustum;
/* Snapshot the camera and viewport. Flat boxes are valid. A miss leaves diagnostics unchanged. */
v3d_frustum *v3d_frustum_new(const v3d_camera *camera, int32_t width, int32_t height);
bool v3d_frustum_intersects(const v3d_frustum *frustum, const v3d_aabb *bounds);
void v3d_frustum_free(v3d_frustum *frustum);

typedef struct v3d_pixel_rect { int32_t x, y, width, height; } v3d_pixel_rect;
typedef struct v3d_panel {
    v3d_vec3 center;
    float width, height;
    v3d_vec3 right, up;
} v3d_panel;
typedef struct v3d_blend {
    v3d_color tint;
    float opacity;
    bool additive, ignore_depth;
} v3d_blend;
v3d_blend v3d_blend_default(void);
/* Before finish. NULL blend selects white at full opacity. Neither draw writes depth. */
bool v3d_frame_draw_panel(v3d_frame *frame, const v3d_texture *texture,
                          const v3d_panel *panel, const v3d_blend *blend);
bool v3d_frame_draw_sprite(v3d_frame *frame, const v3d_texture *texture, float x, float y,
                           float width, float height, float tilt, const v3d_blend *blend);
/* After finish. Destination origin is top left. */
bool v3d_frame_overlay(v3d_frame *frame, const v3d_texture *texture,
                       v3d_pixel_rect dst, bool flip_x, v3d_color tint);

typedef struct v3d_canvas v3d_canvas;
/* Transparent initial pixels. Paint and rect replace pixels, mask blends coverage.
   All coordinates clip to the canvas. Colors are packed 0xRRGGBB. */
v3d_canvas *v3d_canvas_new(int32_t width, int32_t height);
void v3d_canvas_free(v3d_canvas *canvas);
bool v3d_canvas_paint(v3d_canvas *canvas, int32_t x, int32_t y, uint32_t rgb, uint8_t alpha);
bool v3d_canvas_rect(v3d_canvas *canvas, v3d_pixel_rect rect, uint32_t rgb, uint8_t alpha);
bool v3d_canvas_mask(v3d_canvas *canvas, v3d_pixel_rect rect, uint32_t rgb,
                     const uint8_t *coverage, size_t length);
/* Transfers the buffers once. Free the emptied canvas and the texture separately. */
v3d_texture *v3d_canvas_take_texture(v3d_canvas *canvas);
uint8_t v3d_texture_coverage(const v3d_texture *texture, int32_t x, int32_t y);

/* Combine linear color buffers before finish. Depth and picking stay unchanged.
   Highlights requires a source at least as large as the destination. */
bool v3d_frame_composite(v3d_frame *frame, const v3d_frame *layer, const v3d_blend *blend);
bool v3d_frame_highlights(v3d_frame *frame, const v3d_frame *source, float threshold);
bool v3d_frame_soften(v3d_frame *frame, int32_t radius);
bool v3d_frame_depth_blur(v3d_frame *frame, float focus, float range, int32_t radius);
bool v3d_frame_shift_rows(v3d_frame *frame, int32_t start, int32_t end, int32_t offset);
bool v3d_frame_pan_blur(v3d_frame *frame, int32_t offset, int32_t radius, bool vertical);
bool v3d_frame_zoom_blur(v3d_frame *frame, float zoom, float spread, float dx, float dy);

typedef struct v3d_grade {
    float gain;
    v3d_color flash;
    float vignette, grain;
    uint32_t seed;
    int32_t split;
} v3d_grade;
v3d_grade v3d_grade_default(void);
/* Convert directly to RGB8. NULL applies the identity grade. */
bool v3d_frame_finish_linear(v3d_frame *frame, const v3d_grade *grade);

/* Constructors copy the input. Samples clamp to the endpoints. */
typedef struct v3d_waypoint { float time; v3d_vec3 point; } v3d_waypoint;
typedef struct v3d_spline v3d_spline;
v3d_spline *v3d_spline_new(const v3d_waypoint *points, size_t count);
bool v3d_spline_sample(const v3d_spline *path, float time, v3d_vec3 *out);
void v3d_spline_free(v3d_spline *path);
typedef struct v3d_polyline v3d_polyline;
v3d_polyline *v3d_polyline_new(const v3d_vec3 *points, size_t count);
bool v3d_polyline_sample(const v3d_polyline *path, float fraction, v3d_vec3 *out);
void v3d_polyline_free(v3d_polyline *path);
float v3d_polyline_length(const v3d_polyline *path);
bool v3d_frame_draw_polyline(v3d_frame *frame, const v3d_polyline *path, float fraction,
                             float width, v3d_color color, uint32_t id, bool additive);

typedef struct v3d_fragment {
    v3d_vec3 position, normal;
    float u, v, depth;
    uint32_t object_id;
} v3d_fragment;
/* Synchronous. Fragment is borrowed for this call only. Return linear RGB.
   Do not reenter the renderer. Keep userdata live for all instances of this shader. */
typedef v3d_color (*v3d_shader)(const v3d_fragment *fragment, v3d_color base, void *userdata);
/* NULL clears the callback on this material. Reapply to update existing instances. */
bool v3d_material_set_shader(v3d_material *material, v3d_shader shader, void *userdata);

/* Save finished RGB pixels. Extension selects .png, .ppm, .jpg or .jpeg.
   JPEG quality 1..100, or 0 for 90. Other formats ignore quality. */
bool v3d_frame_save_image(const v3d_frame *frame, const char *path, int32_t jpeg_quality);

enum v3d_stiv_mode {
    V3D_STIV_BRAILLE, V3D_STIV_BRAILLE_MONO, V3D_STIV_ASCII, V3D_STIV_BRAILLE_FOREGROUND,
    V3D_STIV_ASCII_COLOR, V3D_STIV_ASCII_BACKGROUND, V3D_STIV_BLOCKS, V3D_STIV_BLOCKS_GRAY
};
typedef struct v3d_stiv v3d_stiv;
v3d_stiv *v3d_stiv_new(void);
void v3d_stiv_free(v3d_stiv *screen);
void v3d_stiv_invalidate(v3d_stiv *screen);
/* NULL screen yields full text. A screen yields incremental ANSI patches.
   Borrowed UTF-8 until the next STIV render in this context or context destruction. */
const char *v3d_frame_stiv(const v3d_frame *frame, v3d_stiv *screen, int32_t columns,
                           int32_t rows, int32_t mode, bool ansi256);

/* Opt in before begin/render. Counts include depth and mirror passes.
   Timings run from begin to finish and cover the last finish, respectively. */
typedef struct v3d_render_stats {
    uint64_t draw_calls, object_draws, submitted_triangles, clipped_triangles;
    uint64_t rejected_triangles, rasterized_triangles, shaded_pixels, frame_ns, finish_ns;
} v3d_render_stats;
bool v3d_frame_enable_stats(v3d_frame *frame, bool enabled);
bool v3d_frame_get_stats(const v3d_frame *frame, v3d_render_stats *out);

/* Operations return independent handles. Smooth normals use area-weighted
   faces at equal positions. Reversing winding also negates normals. */
v3d_mesh *v3d_mesh_with_normals(const v3d_mesh *mesh, bool smooth);
v3d_mesh *v3d_mesh_reversed_winding(const v3d_mesh *mesh);
v3d_mesh *v3d_mesh_merge(const v3d_mesh *a, const v3d_mesh *b);
v3d_mesh *v3d_mesh_transformed(const v3d_mesh *mesh, v3d_vec3 position, v3d_vec3 rotation, v3d_vec3 scale);
bool v3d_mesh_bounds(const v3d_mesh *mesh, v3d_aabb *out);
size_t v3d_mesh_triangle_count(const v3d_mesh *mesh);
bool v3d_mesh_triangle_at(const v3d_mesh *mesh, size_t index, v3d_triangle *out);

/* Orthographic height is a positive vertical span in world units. */
bool v3d_frame_begin_ortho(v3d_frame *frame, const v3d_camera *camera, float span, v3d_color background);
bool v3d_frame_render_ortho(v3d_frame *frame, const v3d_scene *scene, const v3d_camera *camera,
                            float span, const v3d_render_options_v2 *options);
bool v3d_camera_ray_ortho(const v3d_camera *camera, float span, int32_t width, int32_t height,
                         float x, float y, v3d_ray *out);
v3d_frustum *v3d_frustum_new_ortho(const v3d_camera *camera, float span, int32_t width, int32_t height);

enum v3d_debug_mode { V3D_DEBUG_WIREFRAME, V3D_DEBUG_NORMALS, V3D_DEBUG_BOUNDS };
/* Overlay depth-tested lines before finish. Normal length is in world units. */
bool v3d_frame_draw_debug(v3d_frame *frame, const v3d_scene *scene, int32_t mode,
                          v3d_color tint, float normal_length);
/* Replace RGB directly, preserving depth and picks. */
bool v3d_frame_visualize_depth(v3d_frame *frame, float near_depth, float far_depth);
bool v3d_frame_visualize_ids(v3d_frame *frame);

/* Complete renders only. 1 disables, 2..4 samples per axis. The larger
   internal frame must fit the normal dimension limit. Picks use nearest depth. */
bool v3d_frame_set_supersampling(v3d_frame *frame, int32_t factor);

/* Take an owned snapshot of finished RGB8, including overlays. */
v3d_texture *v3d_frame_to_texture(const v3d_frame *frame);
/* Before finish. Span zero selects perspective. NULL scissor selects the whole
   viewport. Both rectangles are in destination pixels. */
bool v3d_frame_draw_view(v3d_frame *frame, const v3d_scene *scene, const v3d_camera *camera,
                         float ortho_span, const v3d_render_options_v2 *options,
                         v3d_pixel_rect viewport, const v3d_pixel_rect *scissor);

/* Transforms and animation keys are local. Parent zero detaches. Removing
   a parent detaches its direct children, preserving their local transforms. */
bool v3d_scene_add_group(v3d_scene *scene, uint32_t id);
bool v3d_scene_set_parent(v3d_scene *scene, uint32_t child, uint32_t parent);
bool v3d_scene_get_parent(const v3d_scene *scene, uint32_t child, uint32_t *out);
bool v3d_scene_local_to_world(const v3d_scene *scene, uint32_t id, v3d_vec3 point, v3d_vec3 *out);
bool v3d_scene_world_to_local(const v3d_scene *scene, uint32_t id, v3d_vec3 point, v3d_vec3 *out);

enum v3d_easing { V3D_LINEAR, V3D_SMOOTHSTEP, V3D_EASE_IN, V3D_EASE_OUT, V3D_HOLD };
/* One easing per interval or NULL, 0 for linear. Quaternion mode uses shortest arcs. */
bool v3d_scene_set_interpolation(v3d_scene *scene, uint32_t id, bool quaternion,
                                 const int32_t *easing, size_t count);
/* Write a local pose sampled from two object tracks. Weight in [0,1]. */
bool v3d_scene_blend_animations(v3d_scene *scene, uint32_t destination, uint32_t first,
                               uint32_t second, double first_time, double second_time, double weight);

enum v3d_wrap_mode { V3D_WRAP_REPEAT, V3D_WRAP_CLAMP, V3D_WRAP_MIRROR };
enum v3d_color_space { V3D_COLOR_LINEAR, V3D_COLOR_SRGB };
/* Returned texture handles are owned. Level zero is the uploaded image. */
v3d_texture *v3d_texture_with_sampling(const v3d_texture *texture, int32_t wrap_u, int32_t wrap_v,
                                       int32_t color_space, bool mipmaps);
int32_t v3d_texture_mip_count(const v3d_texture *texture);
v3d_texture *v3d_texture_mip_level(const v3d_texture *texture, int32_t level);

/* Spot direction points away from the source. Half-angles are in radians.
   Attenuation is the exponent of (1 - distance/range), normally 2. */
bool v3d_scene_add_spot_light(v3d_scene *scene, v3d_vec3 position, v3d_vec3 direction,
                              v3d_color color, float intensity, float range,
                              float inner_angle, float outer_angle, float attenuation);
bool v3d_scene_add_point_light_ex(v3d_scene *scene, v3d_vec3 position, v3d_color color,
                                  float intensity, float range, float attenuation);
/* Both values in [0,1]. Zero strength disables highlights. */
bool v3d_material_set_specular(v3d_material *material, float strength, float roughness);

#ifdef __cplusplus
}
#endif

#endif
