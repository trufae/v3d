#include "v3d.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

static const v3d_vec3 origin = {0, 0, 0}, unit = {1, 1, 1};
static const v3d_color red = {1, 0, 0}, green = {0, 1, 0}, blue = {0, 0, 1};
static const v3d_color white = {1, 1, 1}, black = {0, 0, 0};

static const uint8_t *center(const v3d_frame *frame) {
    int w = v3d_frame_width(frame), h = v3d_frame_height(frame);
    return v3d_frame_rgb(frame) + 3 * ((h / 2) * w + w / 2);
}

static void test_scene(v3d_frame *frame, const v3d_camera *camera) {
    v3d_scene *scene = v3d_scene_new();
    assert(scene);
    v3d_scene_set_background(scene, blue);
    v3d_scene_set_ambient(scene, black);
    v3d_scene_add_directional_light(scene, (v3d_vec3){0, 0, 1}, white, 1);
    assert(!v3d_scene_add_box(scene, 0, unit, red));
    assert(v3d_scene_add_box(scene, 42, unit, red));
    assert(!v3d_scene_add_box(scene, 42, unit, green));
    assert(v3d_last_error_code() == V3D_DUPLICATE_ID);
    assert(!v3d_frame_render(frame, scene, NULL, NULL));
    assert(v3d_frame_render(frame, scene, camera, NULL));
    assert(center(frame)[0] > 170 && !center(frame)[1] && !center(frame)[2]);
    assert(v3d_frame_rgb(frame)[2] > 170);
    v3d_render_options defaults = v3d_render_options_default();
    assert(defaults.exposure == 1 && !defaults.shadows && !defaults.depth_prepass);
    const v3d_render_options shadows = {.shadows = true};
    assert(v3d_frame_render(frame, scene, camera, &shadows));
    assert(center(frame)[0] > 170);

    v3d_hit hit;
    v3d_projection p;
    assert(v3d_frame_project(frame, origin, &p));
    assert(p.x == 32 && p.y == 24 && p.depth == 4);
    v3d_vec3 world;
    assert(v3d_frame_unproject(frame, p, &world) && world.z == 0);
    v3d_ray ray;
    v3d_raycast_hit surface;
    assert(v3d_camera_ray(camera, 64, 48, 32, 24, &ray));
    assert(!v3d_scene_raycast(scene, &ray, 3, &surface));
    assert(v3d_scene_raycast(scene, &ray, 10, &surface));
    assert(surface.object_id == 42 && surface.distance == 3.5f);
    assert(surface.position.z == 0.5f && surface.normal.z == 1 && surface.u == 0.5f);
    assert(!v3d_frame_project(frame, (v3d_vec3){0, 0, 5}, &p));
    assert(!v3d_frame_project(frame, origin, NULL));
    assert(v3d_frame_pick(frame, 32, 24, &hit));
    assert(hit.object_id == 42 && hit.depth > 3.49f && hit.depth < 3.51f);
    assert(!v3d_frame_pick(frame, -1, 24, &hit));
    assert(!v3d_frame_pick(frame, 0, 0, &hit));
    assert(!v3d_frame_pick(frame, 32, 24, NULL));

    assert(v3d_frame_begin(frame, camera, black));
    v3d_frame_draw_point(frame, (v3d_vec3){0, 0, 1}, 0, green, 23, false);
    const v3d_render_options prepass = {.depth_prepass = true};
    assert(v3d_frame_draw_scene(frame, scene, &prepass));
    v3d_frame_finish(frame, 1, 0);
    assert(v3d_frame_pick(frame, 32, 24, &hit) && hit.object_id == 23);
    assert(v3d_frame_pick(frame, 33, 24, &hit) && hit.object_id == 42);
    assert(!v3d_frame_rgb(frame)[2]);
    v3d_scene_clear_lights(scene);
    v3d_scene_add_point_light(scene, camera->position, white, 2, 10);
    v3d_scene_set_fog(scene, blue, 0.02f);
    assert(v3d_scene_set_material(scene, 42, green, false, 0.2f));
    const v3d_render_options options = {1, 0.1f, true, true};
    assert(v3d_frame_render(frame, scene, camera, &options));
    assert(center(frame)[1] > center(frame)[2] && center(frame)[2] > 0);
    assert(v3d_scene_set_transform(scene, 42, (v3d_vec3){10, 0, 0}, origin, unit));
    assert(v3d_frame_render(frame, scene, camera, NULL));
    assert(!v3d_frame_pick(frame, 32, 24, &hit));
    assert(v3d_scene_remove(scene, 42));
    assert(!v3d_scene_remove(scene, 42));
    assert(!v3d_scene_set_material(scene, 42, red, false, 0));
    v3d_scene_clear(scene);

    v3d_triangle mesh[] = {
        {{{-1, -1, 0}, {0, 0, 1}, 0, 0},
         {{ 1, -1, 0}, {0, 0, 1}, 1, 0},
         {{ 0,  1, 0}, {0, 0, 1}, 0, 1}}
    };
    uint8_t texel[] = {0, 255, 0};
    assert(!v3d_scene_add_mesh(scene, 7, NULL, 1, white));
    assert(!v3d_scene_add_mesh(scene, 7, mesh, SIZE_MAX, white));
    assert(v3d_scene_add_mesh(scene, 7, mesh, 1, white));
    assert(!v3d_scene_set_texture(scene, 7, 2, 1, texel, sizeof(texel), false));
    assert(v3d_scene_set_texture(scene, 7, 1, 1, texel, sizeof(texel), true));
    assert(v3d_scene_set_material(scene, 7, white, true, 0));
    memset(mesh, 0, sizeof(mesh));
    memset(texel, 0, sizeof(texel));
    assert(v3d_frame_render(frame, scene, camera, NULL));
    assert(!center(frame)[0] && center(frame)[1] > 170 && !center(frame)[2]);
    assert(v3d_frame_pick(frame, 32, 24, &hit) && hit.object_id == 7);
    assert(v3d_scene_clear_texture(scene, 7));
    assert(v3d_frame_render(frame, scene, camera, NULL));
    assert(center(frame)[0] > 170 && center(frame)[2] > 170);
    v3d_scene_clear(scene);
    assert(v3d_frame_render(frame, scene, camera, NULL));
    assert(!v3d_frame_pick(frame, 32, 24, &hit));
    v3d_scene_free(scene);
}

static void test_immediate(v3d_frame *frame, v3d_camera camera) {
    v3d_hit hit;
    assert(v3d_frame_begin(frame, &camera, black));
    v3d_frame_draw_triangle(frame, (v3d_vec3){-1, -1, 0}, (v3d_vec3){1, -1, 0},
                            (v3d_vec3){0, 1, 0}, red, 1);
    assert(v3d_frame_pick(frame, 32, 24, &hit) && hit.object_id == 1);
    v3d_frame_draw_line(frame, (v3d_vec3){-1, 0, 1}, (v3d_vec3){1, 0, 1}, 2, green, 2, false);
    v3d_frame_draw_point(frame, (v3d_vec3){0, 0, 2}, 0, blue, 3, true);
    v3d_frame_finish(frame, 1, 0);
    assert(v3d_frame_pick(frame, 32, 24, &hit) && hit.object_id == 2);
    assert(!center(frame)[0] && center(frame)[1] > 170 && center(frame)[2] > 170);
    camera.fov = 180;
    assert(!v3d_frame_begin(frame, &camera, black));
}

static void test_batch(v3d_frame *f, const v3d_camera *camera) {
    v3d_scene *s = v3d_scene_new();
    for (uint32_t i = 1; i <= 3; i++) assert(v3d_scene_add_box(s, i, unit, red));
    assert(v3d_scene_remove(s, 2));
    v3d_transform_update updates[] = {
        {1, {10, 0, 0}, origin, unit}, {2, origin, origin, unit}
    };
    v3d_hit hit;
    assert(!v3d_scene_set_transforms(s, updates, 2));
    assert(v3d_frame_render(f, s, camera, NULL));
    assert(v3d_frame_pick(f, 32, 24, &hit) && hit.object_id == 1);
    updates[1].id = 3;
    assert(v3d_scene_set_transforms(s, updates, 2));
    assert(v3d_frame_render(f, s, camera, NULL));
    assert(v3d_frame_pick(f, 32, 24, &hit) && hit.object_id == 3);
    v3d_scene_clear(s);
    assert(v3d_scene_add_box(s, 3, unit, green));
    v3d_scene_free(s);
}

static void test_resources(void) {
    v3d_frame *f = v3d_frame_new(16, 16);
    v3d_camera c = v3d_look_at((v3d_vec3){0, 0, 3}, origin);
    v3d_scene *s = v3d_scene_new();
    v3d_mesh *mesh = v3d_mesh_box(unit);
    uint8_t rgb[] = {0, 255, 0};
    v3d_texture *tex = v3d_texture_new(1, 1, rgb, sizeof(rgb));
    v3d_material *mat = v3d_material_new(white, true, 0);
    assert(tex && mesh && mat && v3d_material_set_texture(mat, tex, false));
    v3d_texture_free(tex);
    rgb[1] = 0;
    assert(v3d_scene_add_instance(s, 1, mesh, mat));
    assert(v3d_scene_add_instance(s, 2, mesh, mat));
    v3d_mesh_free(mesh);
    assert(v3d_material_set_texture(mat, NULL, false));
    assert(v3d_scene_apply_material(s, 2, mat));
    v3d_material_free(mat);
    assert(v3d_frame_render(f, s, &c, NULL));
    assert(!center(f)[0] && center(f)[1] > 170);
    assert(v3d_scene_remove(s, 1));
    assert(v3d_frame_render(f, s, &c, NULL) && center(f)[0] > 170);
    v3d_frame_free(f);
    v3d_scene_free(s);
}

static void test_cutout(void) {
    v3d_frame *f = v3d_frame_new(16, 16);
    v3d_camera c = v3d_look_at((v3d_vec3){0, 0, 3}, origin);
    v3d_scene *s = v3d_scene_new();
    v3d_mesh *mesh = v3d_mesh_box(unit);
    uint8_t rgb[] = {255, 0, 0}, alpha = 64;
    assert(!v3d_texture_alpha(1, 1, rgb, 3, &alpha, 0));
    v3d_texture *tex = v3d_texture_alpha(1, 1, rgb, 3, &alpha, 1);
    alpha = 255;
    v3d_material *mat = v3d_material_new(white, true, 0);
    assert(tex && v3d_material_set_texture(mat, tex, false));
    assert(!v3d_material_set_alpha_test(mat, 2));
    assert(v3d_material_set_alpha_test(mat, 0.5f));
    assert(v3d_scene_add_instance(s, 1, mesh, mat));
    v3d_hit hit;
    assert(v3d_frame_render(f, s, &c, NULL) && !v3d_frame_pick(f, 8, 8, &hit));
    assert(v3d_material_set_alpha_test(mat, 0.1f));
    assert(v3d_material_set_blend(mat, 0.5f, false));
    assert(v3d_scene_apply_material(s, 1, mat));
    assert(v3d_frame_render(f, s, &c, NULL) && !v3d_frame_pick(f, 8, 8, &hit));
    assert(center(f)[0] > 0 && center(f)[0] < 170);
    assert(v3d_material_set_blend(mat, 1, true));
    assert(v3d_scene_apply_material(s, 1, mat));
    assert(v3d_frame_render(f, s, &c, NULL) && v3d_frame_pick(f, 8, 8, &hit));
    v3d_texture_free(tex);
    v3d_mesh_free(mesh);
    v3d_material_free(mat);
    v3d_scene_free(s);
    v3d_frame_free(f);
}

static void test_camera(void) {
    v3d_camera camera = v3d_look_at((v3d_vec3){0, 0, 4}, origin);
    assert(v3d_camera_move_local(&camera, (v3d_vec3){0, 0, 1}));
    assert(camera.position.z == 3 && camera.target.z == -1);
    assert(v3d_camera_turn(&camera, 1.57079633f, 0));
    assert(camera.target.x > 3.99f && camera.target.z > 2.99f);
    assert(v3d_camera_bank(&camera, 1.57079633f));
    assert(camera.up.y < 0.001f && camera.up.z < -0.99f);
    assert(v3d_camera_move_local(&camera, (v3d_vec3){0, 1, 0}));
    assert(camera.position.z < 2.01f);
}

static void test_camera_validation(v3d_frame *frame) {
    v3d_scene *scene = v3d_scene_new();
    v3d_ray ray = {unit, unit};
    v3d_collision hit;
    v3d_camera c = v3d_look_at((v3d_vec3){0, 0, 3}, origin);
    assert(v3d_camera_validate(&c));
    c.target.x = NAN;
    v3d_clear_error();
    assert(!v3d_frame_render(frame, scene, &c, NULL));
    assert(v3d_last_error_code() == V3D_INVALID_ARGUMENT);
    assert(!v3d_frame_begin(frame, &c, black));
    assert(!v3d_camera_ray(&c, 8, 8, 4, 4, &ray));
    assert(ray.origin.z == 1 && ray.direction.x == 1);
    assert(!v3d_camera_turn(&c, 1, 0));
    assert(!v3d_camera_bank(&c, 1));
    assert(!v3d_camera_move_local(&c, unit));
    assert(!v3d_scene_move_camera(scene, &c, unit, origin, &hit));
    assert(v3d_last_error_code() == V3D_INVALID_ARGUMENT);
    assert(isnan(c.target.x) && c.position.z == 3 && c.up.y == 1);

    c = v3d_look_at(origin, origin);
    assert(!v3d_camera_validate(&c));
    c.target.z = -1;
    c.up = origin;
    assert(!v3d_camera_validate(&c));
    c.up.z = 1;
    assert(!v3d_camera_validate(&c));
    c.up.y = INFINITY;
    assert(!v3d_camera_validate(&c));
    c.up = (v3d_vec3){0, 1, 0};
    assert(!v3d_camera_move_local(&c, (v3d_vec3){0, 0, 1e30f}));
    assert(c.position.z == 0 && c.target.z == -1);
    c.near_clip = c.far_clip;
    assert(!v3d_camera_validate(&c));

    for (int sign = -1; sign <= 1; sign += 2) {
        c = v3d_look_at(origin, (v3d_vec3){0, sign, 0});
        assert(v3d_camera_ray(&c, 8, 8, 4, 4, &ray));
        assert(ray.direction.y * sign > 0.999f);
    }
    v3d_scene_free(scene);
}

static void test_collision(void) {
    v3d_scene *s = v3d_scene_new();
    v3d_aabb box = {{-1,-1,-1}, {1,1,1}}, bounds;
    v3d_collision hit;
    assert(v3d_scene_add_box(s, 22, (v3d_vec3){2,2,2}, red));
    assert(v3d_scene_set_collider(s, 22, &box));
    assert(v3d_scene_set_transform(s, 22, origin, origin, (v3d_vec3){3,1,1}));
    assert(v3d_scene_collision_bounds(s, 22, &bounds) && bounds.max.x == 3);
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    assert(v3d_scene_sweep(s, c.position, (v3d_vec3){0,0,-4}, origin, &hit));
    assert(hit.object_id == 22 && hit.fraction == 0.5f && hit.normal.z == 1);
    assert(v3d_scene_move_camera(s, &c, (v3d_vec3){0,0,4}, origin, &hit));
    assert(c.position.z > 1 && c.position.z < 1.01f);
    assert(v3d_scene_set_collider(s, 22, NULL));
    assert(!v3d_scene_move_camera(s, &c, (v3d_vec3){0,0,4}, origin, &hit));
    assert(c.position.z < -2.9f && v3d_last_error_code() == V3D_NOT_FOUND);
    v3d_scene_free(s);
}

static void test_animation(void) {
    v3d_scene *s = v3d_scene_new();
    v3d_keyframe keys[] = {{0, origin, origin, unit}, {2, {4,0,0}, origin, unit}};
    v3d_aabb box = {{-1,-1,-1}, {1,1,1}}, bounds;
    assert(v3d_scene_add_box(s, 1, unit, red));
    assert(v3d_scene_set_collider(s, 1, &box));
    assert(v3d_scene_set_animation(s, 1, keys, 2, true));
    keys[1].time = 0;
    assert(!v3d_scene_set_animation(s, 1, keys, 2, true));
    assert(v3d_scene_animate(s, 3));
    assert(v3d_scene_collision_bounds(s, 1, &bounds) && bounds.min.x == 1);
    assert(v3d_scene_set_animation(s, 1, NULL, 0, false));
    assert(v3d_scene_animate(s, 0));
    assert(v3d_scene_collision_bounds(s, 1, &bounds) && bounds.min.x == 1);
    v3d_scene_free(s);
}

static void test_indexed(void) {
    v3d_vertex vertices[] = {
        {{-1,-1,0}, {0,0,1}, 0,0}, {{1,-1,0}, {0,0,1}, 1,0}, {{0,1,0}, {0,0,1}, 0,1}
    };
    uint32_t indices[] = {0,1,2};
    assert(!v3d_mesh_indexed(vertices, 2, indices, 3));
    v3d_mesh *m = v3d_mesh_indexed(vertices, 3, indices, 3);
    memset(vertices, 0, sizeof(vertices));
    v3d_scene *s = v3d_scene_new();
    v3d_material *mat = v3d_material_new(red, true, 0);
    assert(v3d_scene_add_instance(s, 1, m, mat));
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    v3d_frame *f = v3d_frame_new(16, 16);
    assert(v3d_frame_render(f, s, &c, NULL) && center(f)[0] > 170);
    v3d_frame_free(f);
    v3d_material_free(mat);
    v3d_scene_free(s);
    v3d_mesh_free(m);
}

static void test_shapes(void) {
    v3d_mesh *meshes[] = {
        v3d_mesh_sphere(1, 8, 8),
        v3d_mesh_capsule(1, 1, 8, 8),
        v3d_mesh_cylinder(1, 1, 8),
        v3d_mesh_cone(1, 1, 8),
        v3d_mesh_torus(2, 1, 8, 8),
        v3d_mesh_plane(1, 1),
        v3d_mesh_grid(1, 1, 8, 8)
    };
    for (size_t i = 0; i < sizeof(meshes)/sizeof(meshes[0]); ++i) {
        assert(meshes[i]);
        v3d_mesh_free(meshes[i]);
    }
    assert(!v3d_mesh_sphere(1, 2, 8));
}

static void test_models(void) {
    v3d_mesh *m = v3d_mesh_parse_obj("v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n");
    assert(m);
    v3d_mesh_free(m);
    assert(!v3d_mesh_parse_obj("f 1 2 3"));
    assert(!v3d_mesh_parse_gltf((const uint8_t *)"glTF", 4, 0, 0));
    m = v3d_mesh_load_obj("tests/data/quad.obj");
    assert(m);
    v3d_mesh_free(m);
    m = v3d_mesh_load_gltf("tests/data/triangle.gltf", 0, 0);
    assert(m);
    v3d_mesh_free(m);
}

static void test_object_ids(void) {
    v3d_scene *s = v3d_scene_new();
    assert(v3d_scene_add_box(s, 7, unit, red));
    assert(v3d_scene_add_box(s, 4, unit, green));
    assert(v3d_scene_add_box(s, 3, unit, blue));
    assert(v3d_scene_object_count(s) == 3 && v3d_scene_object_id(s, 1) == 4);
    assert(v3d_scene_remove(s, 4));
    assert(!v3d_scene_has_object(s, 4) && v3d_scene_has_object(s, 3));
    assert(v3d_scene_object_id(s, 1) == 3 && !v3d_scene_object_id(s, 2));
    v3d_scene_clear(s);
    assert(!v3d_scene_object_count(s) && !v3d_scene_has_object(s, 3));
    v3d_scene_free(s);
}

static void test_render_options(void) {
    v3d_frame *f = v3d_frame_new(16, 16);
    v3d_scene *s = v3d_scene_new();
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    assert(v3d_scene_add_box(s, 1, unit, red));
    v3d_render_options_v2 o = v3d_render_options_v2_default();
    assert(o.exposure == 1 && o.bloom == 0 && o.reflections && o.bump_mapping);
    assert(o.bilinear_textures && o.fog && !o.shadows && !o.depth_prepass && !o.track_triangles);
    uint32_t triangle;
    assert(v3d_frame_render_v2(f, s, &c, NULL) && center(f)[0] > 0);
    assert(!v3d_frame_triangle_at(f, 8, 8, &triangle));
    o.track_triangles = true;
    o.exposure = 0;
    assert(v3d_frame_render_v2(f, s, &c, &o) && center(f)[0] == 0);
    assert(v3d_frame_triangle_at(f, 8, 8, &triangle) && triangle < 12);
    assert(v3d_frame_begin(f, &c, black));
    assert(v3d_frame_draw_scene_v2(f, s, &o));
    v3d_frame_finish(f, 1, 0);
    assert(center(f)[0] > 0 && v3d_frame_triangle_at(f, 8, 8, &triangle));
    v3d_frame_free(f);
    v3d_scene_free(s);
}

static void test_material_descriptor(void) {
    v3d_material_desc d = v3d_material_desc_default();
    assert(d.color.r == 1 && d.color.g == 1 && d.color.b == 1 && d.opacity == 1);
    assert(!d.texture && !d.bump_texture && d.bump_strength == 1 && !d.unlit && !d.no_shadow);
    assert(!d.alpha_blend && !d.blend_write_depth && !d.alpha_test && !d.reflection);
    v3d_scene *s = v3d_scene_new();
    v3d_frame *f = v3d_frame_new(16, 16);
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    v3d_mesh *mesh = v3d_mesh_box(unit);
    v3d_texture *tex = v3d_texture_new(1, 1, (uint8_t[]){0,255,0}, 3);
    d.texture = tex;
    d.unlit = true;
    v3d_material *m = v3d_material_create(&d);
    assert(m && v3d_scene_add_instance(s, 1, mesh, m));
    v3d_texture_free(tex);
    v3d_material_free(m);
    v3d_mesh_free(mesh);
    assert(v3d_frame_render(f, s, &c, NULL) && center(f)[1] > 170);
    d.texture = NULL;
    d.color = red;
    assert(v3d_scene_set_material_desc(s, 1, &d));
    d.opacity = NAN;
    assert(!v3d_scene_set_material_desc(s, 1, &d));
    assert(!v3d_material_create(&d) && !v3d_material_create(NULL));
    assert(v3d_frame_render(f, s, &c, NULL) && center(f)[0] > 170 && !center(f)[1]);
    v3d_frame_free(f);
    v3d_scene_free(s);
}

static void test_scale(void) {
    v3d_scene *s = v3d_scene_new();
    v3d_transform_update t;
    assert(v3d_scene_add_box(s, 7, unit, red));
    assert(v3d_scene_set_transform(s, 7, unit, origin, (v3d_vec3){1,2,3}));
    assert(v3d_scene_set_uniform_scale(s, 7, 2));
    assert(v3d_scene_get_transform(s, 7, &t) && t.id == 7 && t.position.x == 1);
    assert(t.scale.x == 2 && t.scale.y == 2 && t.scale.z == 2);
    assert(v3d_scene_set_scale(s, 7, (v3d_vec3){-1,2,3}));
    assert(!v3d_scene_set_uniform_scale(s, 7, NAN));
    assert(v3d_scene_get_transform(s, 7, &t) && t.scale.x == -1 && t.scale.z == 3);
    v3d_scene_free(s);
}

static void test_contexts(void) {
    v3d_clear_error();
    v3d_context *a = v3d_context_new();
    v3d_scene *s = v3d_scene_new();
    v3d_frame *f = v3d_frame_new(16, 16);
    v3d_mesh *mesh = v3d_mesh_box(unit);
    v3d_material *m = v3d_material_new(red, true, 0);
    v3d_texture *tex = v3d_texture_new(1, 1, (uint8_t[]){255,255,255}, 3);
    assert(a && s && f && mesh && m && tex);
    assert(v3d_scene_add_instance(s, 1, mesh, m));
    assert(!v3d_scene_remove(s, 42) && v3d_last_error_code() == V3D_NOT_FOUND);
    v3d_context *b = v3d_context_new();
    assert(b && v3d_last_error_code() == V3D_OK);
    v3d_scene *other = v3d_scene_new();
    v3d_material *local = v3d_material_new(white, false, 0);
    assert(!v3d_scene_add_instance(other, 1, mesh, local));
    assert(!v3d_material_set_texture(local, tex, false));
    assert(!v3d_material_set_alpha_test(m, 0.1f));
    assert(!v3d_frame_rgb(f));
    v3d_scene_clear(s);
    v3d_frame_free(f);
    assert(v3d_last_error_code() == V3D_INVALID_ARGUMENT);
    v3d_context *c = v3d_context_new();
    assert(c && v3d_context_make_current(a));
    assert(v3d_last_error_code() == V3D_NOT_FOUND);
    assert(v3d_scene_has_object(s, 1) && v3d_frame_width(f) == 16);
    assert(v3d_context_free(c));
    assert(v3d_context_free(a));
    assert(v3d_last_error_code() == V3D_INVALID_ARGUMENT);
    assert(v3d_context_free(b));
    assert(v3d_context_free(NULL) && v3d_last_error_code() == V3D_OK);
}

static void test_limits(void) {
    v3d_limits limits = v3d_get_limits();
    assert(limits.max_dimension == 4096 && limits.max_point_radius == 8);
    assert(limits.max_line_radius == 5 && limits.min_ray_distance > 0);
    assert(!v3d_frame_new(1, limits.max_dimension + 1));
    assert(!v3d_mesh_grid(1, 1, limits.max_subdivisions + 1, 1));
    assert(!v3d_mesh_capsule(1, 1, 4, limits.max_capsule_rings + 1));
}

static void test_colors(void) {
    uint8_t bytes[3];
    assert(v3d_color_to_rgb8(v3d_color_rgb24(0xff123456), bytes));
    assert(bytes[0] == 0x12 && bytes[1] == 0x34 && bytes[2] == 0x56);
    assert(v3d_color_to_rgb24(v3d_color_rgb8(255, 128, 1)) == 0xff8001);
    assert(v3d_color_to_rgb24(v3d_color_rgb(2, 0.5f, -1)) == 0xff8000);
    assert(v3d_color_to_rgb24(v3d_color_rgb(NAN, INFINITY, 0)) == 0);
    assert(!v3d_color_to_rgb8(red, NULL));
}

static void test_reflections(void) {
    v3d_scene *s = v3d_scene_new();
    v3d_frame *f = v3d_frame_new(17, 17);
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    v3d_mesh *box = v3d_mesh_box(unit);
    v3d_material *m = v3d_material_new(red, true, 0);
    v3d_texture *t = v3d_texture_new(1, 1, (uint8_t[]){0,0,255}, 3);
    assert(v3d_scene_set_environment(s, t));
    v3d_texture_free(t);
    assert(v3d_material_set_reflection(m, V3D_REFLECTION_ENVIRONMENT, 1));
    assert(v3d_scene_add_instance(s, 1, box, m));
    assert(v3d_frame_render(f, s, &c, NULL) && center(f)[2] > 170);
    v3d_mirror_plane p = {{0,0,0.5f},{0,0,1}};
    assert(v3d_scene_set_mirror(s, &p));
    p.normal = origin;
    assert(!v3d_scene_set_mirror(s, &p));
    v3d_scene_set_background(s, green);
    assert(v3d_material_set_reflection(m, V3D_REFLECTION_PLANAR, 1));
    assert(!v3d_material_set_reflection(m, 99, 1));
    assert(v3d_scene_apply_material(s, 1, m));
    assert(v3d_frame_render(f, s, &c, NULL) && center(f)[1] > 170);
    assert(v3d_scene_set_mirror(s, NULL) && v3d_scene_set_environment(s, NULL));
    v3d_material_free(m);
    v3d_mesh_free(box);
    v3d_scene_free(s);
    v3d_frame_free(f);
}

static void test_frustum(void) {
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    assert(!v3d_frustum_new(&c, 0, 20));
    v3d_frustum *f = v3d_frustum_new(&c, 40, 20);
    v3d_aabb b = {{-1,-1,0},{1,1,0}};
    c.position = origin;
    assert(f && v3d_frustum_intersects(f, &b));
    v3d_clear_error();
    b.min.z = b.max.z = 5;
    assert(!v3d_frustum_intersects(f, &b) && v3d_last_error_code() == V3D_OK);
    b.max.z = 4;
    assert(!v3d_frustum_intersects(f, &b) && v3d_last_error_code() == V3D_INVALID_ARGUMENT);
    v3d_frustum_free(f);
}

static void test_panels(void) {
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    v3d_frame *f = v3d_frame_new(16, 16);
    v3d_texture *t = v3d_texture_new(1, 1, (uint8_t[]){255,255,255}, 3);
    v3d_panel p = {origin, 2, 2, {1,0,0}, {0,1,0}};
    v3d_blend b = v3d_blend_default();
    assert(b.opacity == 1 && b.tint.g == 1 && !b.additive && !b.ignore_depth);
    b.tint = red;
    assert(v3d_frame_begin(f, &c, black));
    assert(v3d_frame_draw_panel(f, t, &p, &b));
    v3d_frame_finish(f, 1, 0);
    assert(center(f)[0] > 170 && !center(f)[1]);
    assert(v3d_frame_draw_sprite(f, t, 8, 8, 4, 4, 0, NULL));
    v3d_frame_finish(f, 1, 0);
    assert(center(f)[1] > 170);
    assert(v3d_frame_overlay(f, t, (v3d_pixel_rect){-1,-1,12,12}, true, blue));
    assert(center(f)[2] == 255 && !center(f)[0]);
    b.opacity = NAN;
    assert(!v3d_frame_draw_panel(f, t, &p, &b));
    v3d_frame_free(f);
    v3d_texture_free(t);
}

static void test_canvas(void) {
    v3d_canvas *c = v3d_canvas_new(3, 2);
    v3d_pixel_rect r = {-1,0,2,2};
    assert(c && v3d_canvas_rect(c, r, 0xff0000, 100));
    assert(v3d_canvas_paint(c, 1, 0, 0x00ff00, 255));
    const uint8_t mask[] = {0, 0, 0, 255};
    assert(!v3d_canvas_mask(c, r, 0xff, mask, 3));
    assert(v3d_canvas_mask(c, r, 0xff, mask, 4));
    v3d_texture *t = v3d_canvas_take_texture(c);
    assert(t && !v3d_canvas_take_texture(c) && !v3d_canvas_paint(c, 0, 0, 0, 0));
    v3d_canvas_free(c);
    assert(v3d_texture_coverage(t, 0, 0) == 100 && v3d_texture_coverage(t, 0, 1) == 255);
    assert(v3d_texture_coverage(t, 2, 1) == 0);
    v3d_frame *f = v3d_frame_new(3, 2);
    assert(v3d_frame_overlay(f, t, (v3d_pixel_rect){0,0,3,2}, false, white));
    assert(v3d_frame_rgb(f)[4] == 255 && v3d_frame_rgb(f)[11] == 255);
    v3d_frame_free(f);
    v3d_texture_free(t);
}

static void test_composite(void) {
    v3d_frame *f = v3d_frame_new(17, 17), *glow = v3d_frame_new(9, 9);
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    assert(v3d_frame_begin(f, &c, black));
    v3d_frame_draw_point(f, origin, 0, (v3d_color){4,0,0}, 7, false);
    assert(!v3d_frame_highlights(f, glow, 0));
    assert(v3d_frame_highlights(glow, f, 0.1f));
    assert(v3d_frame_soften(glow, 1));
    v3d_blend b = v3d_blend_default();
    b.additive = true;
    assert(v3d_frame_composite(f, glow, &b));
    v3d_frame_finish(f, 1, 0);
    assert(center(f)[3] > 0);
    assert(!v3d_frame_depth_blur(f, 2, 0, 1));
    assert(v3d_frame_depth_blur(f, 2, 1, 1));
    assert(v3d_frame_shift_rows(f, 1, 16, -1));
    assert(v3d_frame_pan_blur(f, 1, 1, true));
    assert(v3d_frame_zoom_blur(f, 1, 0.1f, 0, 0));
    v3d_hit hit;
    assert(v3d_frame_pick(f, 8, 8, &hit) && hit.object_id == 7);
    v3d_frame_free(glow);
    v3d_frame_free(f);
}

static void test_grade(void) {
    v3d_frame *f = v3d_frame_new(4, 4);
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    assert(v3d_frame_begin(f, &c, red));
    assert(v3d_frame_finish_linear(f, NULL) && center(f)[0] == 255);
    v3d_grade g = v3d_grade_default();
    assert(g.gain == 1 && g.grain == 0 && g.split == 0);
    g.gain = 0.5f;
    g.flash = blue;
    assert(v3d_frame_finish_linear(f, &g) && center(f)[0] == 128 && center(f)[2] == 255);
    g.gain = NAN;
    assert(!v3d_frame_finish_linear(f, &g) && center(f)[0] == 128);
    v3d_frame_free(f);
}

static void test_paths(void) {
    v3d_waypoint keys[] = {{0,origin},{2,unit}};
    v3d_spline *s = v3d_spline_new(keys, 2);
    v3d_vec3 p;
    keys[1].time = 0;
    assert(!v3d_spline_new(keys, 2));
    assert(s && v3d_spline_sample(s, 1, &p) && p.x == 0.5f);
    v3d_spline_free(s);
    v3d_vec3 points[] = {{-1,0,0},origin,origin,{0,1,0}};
    v3d_polyline *line = v3d_polyline_new(points, 4);
    points[1].x = 5;
    assert(line && v3d_polyline_length(line) == 2);
    assert(v3d_polyline_sample(line, 0.75f, &p) && p.x == 0 && p.y == 0.5f);
    v3d_frame *f = v3d_frame_new(16, 16);
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    assert(v3d_frame_begin(f, &c, black));
    assert(v3d_frame_draw_polyline(f, line, 0.5f, 1, red, 19, false));
    v3d_hit hit;
    assert(v3d_frame_pick(f, 8, 8, &hit) && hit.object_id == 19);
    assert(!v3d_frame_pick(f, 8, 6, &hit));
    v3d_polyline_free(line);
    v3d_frame_free(f);
}

static v3d_color shade_green(const v3d_fragment *frag, v3d_color base, void *userdata) {
    assert(frag && frag->object_id == 42 && frag->depth > 0 && base.r == 1);
    ++*(int *)userdata;
    return green;
}

static void test_shader(void) {
    int calls = 0;
    v3d_material *m = v3d_material_new(red, true, 0);
    v3d_mesh *mesh = v3d_mesh_box(unit);
    v3d_scene *s = v3d_scene_new();
    v3d_frame *f = v3d_frame_new(16, 16);
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    assert(v3d_frame_resize(f, 65, 65));
    assert(v3d_frame_set_workers(f, 4));
    assert(v3d_material_set_shader(m, shade_green, &calls));
    assert(v3d_scene_add_instance(s, 42, mesh, m));
    assert(v3d_material_set_shader(m, NULL, NULL));
    assert(v3d_frame_render(f, s, &c, NULL) && calls > 0 && center(f)[1] > 170);
    calls = 0;
    assert(v3d_scene_apply_material(s, 42, m));
    assert(v3d_frame_render(f, s, &c, NULL) && calls == 0 && center(f)[0] > 170);
    v3d_scene_free(s);
    v3d_material_free(m);
    v3d_mesh_free(mesh);
    v3d_frame_free(f);
}

static void test_images(const char *dir) {
    v3d_frame *f = v3d_frame_new(16, 16);
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    assert(v3d_frame_begin(f, &c, red) && v3d_frame_finish_linear(f, NULL));
    assert(!v3d_frame_save_image(f, NULL, 0));
    assert(!v3d_frame_save_image(f, "invalid.jpg", 101));
    assert(!v3d_frame_save_image(f, "invalid.xyz", 0));
    const char *ext[] = {"png", "jpg", "ppm"};
    const uint8_t signatures[][2] = {{137,80}, {255,216}, {'P','6'}};
    for (int i = 0; i < 3; ++i) {
        char path[1024];
        int n = snprintf(path, sizeof(path), "%s/v3d-export-test.%s", dir, ext[i]);
        assert(n > 0 && (size_t)n < sizeof(path));
        assert(v3d_frame_save_image(f, path, 0));
        FILE *file = fopen(path, "rb");
        assert(file && fgetc(file) == signatures[i][0] && fgetc(file) == signatures[i][1]);
        assert(!fclose(file) && !remove(path));
    }
    v3d_frame_free(f);
}

static void test_terminal(void) {
    v3d_frame *f = v3d_frame_new(8, 8);
    const char *text = v3d_frame_stiv(f, NULL, 4, 2, V3D_STIV_ASCII, false);
    assert(text && strlen(text) == 10 && text[4] == '\n' && text[9] == '\n');
    assert(!v3d_frame_stiv(f, NULL, 0, 2, V3D_STIV_ASCII, false));
    assert(!v3d_frame_stiv(f, NULL, 4, 2, 99, false));
    v3d_stiv *s = v3d_stiv_new();
    text = v3d_frame_stiv(f, s, 4, 2, V3D_STIV_BLOCKS, true);
    assert(s && text && strchr(text, 27));
    text = v3d_frame_stiv(f, s, 4, 2, V3D_STIV_BLOCKS, true);
    assert(text && !*text);
    v3d_stiv_invalidate(s);
    assert(*v3d_frame_stiv(f, s, 4, 2, V3D_STIV_BLOCKS, true));
    v3d_stiv_free(s);
    v3d_frame_free(f);
}

static void test_stats(void) {
    v3d_frame *f = v3d_frame_new(32, 32);
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    v3d_scene *s = v3d_scene_new();
    v3d_render_stats stats;
    assert(v3d_scene_add_box(s, 1, unit, red));
    assert(v3d_frame_enable_stats(f, true));
    assert(v3d_frame_render(f, s, &c, NULL));
    assert(v3d_frame_get_stats(f, &stats) && stats.submitted_triangles == 12);
    assert(stats.draw_calls == 1 && stats.object_draws == 1 && stats.shaded_pixels > 0);
    assert(stats.frame_ns >= stats.finish_ns);
    assert(v3d_frame_begin(f, &c, black));
    assert(v3d_frame_get_stats(f, &stats) && stats.draw_calls == 0 && !stats.frame_ns);
    assert(v3d_frame_enable_stats(f, false));
    assert(v3d_frame_render(f, s, &c, NULL));
    assert(v3d_frame_get_stats(f, &stats) && !stats.submitted_triangles);
    v3d_frame_free(f);
    v3d_scene_free(s);
}

static void test_culling(void) {
    v3d_frame *f = v3d_frame_new(16, 16);
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    v3d_hit hit;
    assert(!v3d_frame_set_workers(NULL, 4));
    assert(!v3d_frame_set_workers(f, 0));
    assert(!v3d_frame_set_workers(f, 65));
    assert(v3d_frame_set_workers(f, 3));
    assert(!v3d_frame_set_culling(NULL, true, true));
    assert(v3d_frame_set_culling(f, true, true));
    assert(v3d_frame_resize(f, 32, 32));
    assert(v3d_frame_begin(f, &c, black));
    v3d_frame_draw_triangle(f, (v3d_vec3){1,-1,0}, (v3d_vec3){-1,-1,0}, (v3d_vec3){0,1,0}, red, 1);
    assert(!v3d_frame_pick(f, 16, 16, &hit));
    assert(v3d_frame_set_culling(f, true, false));
    v3d_frame_draw_triangle(f, (v3d_vec3){1,-1,0}, (v3d_vec3){-1,-1,0}, (v3d_vec3){0,1,0}, red, 1);
    assert(v3d_frame_pick(f, 16, 16, &hit) && hit.object_id == 1);
    v3d_frame_free(f);
}

static void test_pixels(void) {
    v3d_frame *f = v3d_frame_new(2, 2);
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    uint8_t out[18];
    memset(out, 42, sizeof(out));
    assert(v3d_frame_begin(f, &c, red));
    assert(!v3d_frame_finish_into(f, 1, 0, out, 17, 10, V3D_BGRA8));
    assert(!v3d_frame_copy_pixels(f, out, sizeof(out), 7, V3D_RGBA8));
    assert(!v3d_frame_copy_pixels(f, out, SIZE_MAX, 0, V3D_RGB8));
    assert(!v3d_frame_copy_pixels(f, out, sizeof(out), SIZE_MAX, V3D_RGB8));
    assert(!v3d_frame_copy_pixels(f, out, sizeof(out), 0, 100));
    assert(!v3d_frame_copy_pixels(f, NULL, sizeof(out), 0, V3D_RGB8));
    for (size_t i = 0; i < sizeof(out); i++) assert(out[i] == 42);
    assert(v3d_frame_finish_into(f, 1, 0, out, sizeof(out), 10, V3D_BGRA8));
    assert(!out[0] && !out[1] && out[2] > 170 && out[3] == 255);
    assert(out[8] == 42 && out[9] == 42 && !memcmp(out, out + 10, 8));
    assert(v3d_frame_rgb(f)[0] == 0);
    v3d_frame_finish(f, 1, 0);
    assert(v3d_frame_copy_pixels(f, out, sizeof(out), 0, V3D_RGBA8));
    assert(out[0] == v3d_frame_rgb(f)[0] && !out[2] && out[15] == 255);
    v3d_frame_free(f);
}

static void test_mesh_ops(void) {
    v3d_mesh *a = v3d_mesh_box(unit), *b = v3d_mesh_with_normals(a, true);
    v3d_mesh *c = v3d_mesh_reversed_winding(b), *d = v3d_mesh_transformed(c, unit, origin, unit);
    v3d_mesh *m = v3d_mesh_merge(a, d);
    v3d_triangle tri;
    v3d_aabb bounds;
    v3d_mesh_free(a); v3d_mesh_free(b); v3d_mesh_free(c); v3d_mesh_free(d);
    assert(v3d_mesh_triangle_count(m) == 24 && v3d_mesh_triangle_at(m, 23, &tri));
    assert(!v3d_mesh_triangle_at(m, SIZE_MAX, &tri));
    assert(v3d_mesh_bounds(m, &bounds) && bounds.min.x == -0.5f && bounds.max.y == 1.5f);
    v3d_mesh_free(m);
}

static void test_orthographic(void) {
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,4}, origin);
    v3d_frame *f = v3d_frame_new(64, 64);
    v3d_scene *s = v3d_scene_new();
    v3d_ray ray;
    v3d_projection p;
    assert(!v3d_frame_begin_ortho(f, &c, 0, black));
    assert(v3d_frame_render_ortho(f, s, &c, 4, NULL));
    assert(v3d_frame_project(f, unit, &p) && p.x == 48 && p.y == 16);
    assert(v3d_camera_ray_ortho(&c, 4, 64, 64, 48, 16, &ray) && ray.origin.x == 1);
    v3d_frustum *fr = v3d_frustum_new_ortho(&c, 4, 64, 64);
    assert(fr);
    v3d_frustum_free(fr); v3d_scene_free(s); v3d_frame_free(f);
}

static void test_debug_views(void) {
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    v3d_frame *f = v3d_frame_new(32,32);
    v3d_scene *s = v3d_scene_new();
    assert(v3d_scene_add_box(s, 1, unit, red));
    assert(v3d_frame_begin(f, &c, black));
    assert(v3d_frame_draw_debug(f, s, V3D_DEBUG_BOUNDS, white, 0));
    assert(!v3d_frame_draw_debug(f, s, V3D_DEBUG_NORMALS, white, 0));
    assert(v3d_frame_render(f, s, &c, NULL));
    assert(v3d_frame_visualize_depth(f, 2, 4) && center(f)[0] > 180);
    assert(v3d_frame_visualize_ids(f) && center(f)[0] != center(f)[1]);
    v3d_scene_free(s); v3d_frame_free(f);
}

static void test_supersampling(void) {
    v3d_frame *f = v3d_frame_new(32,32);
    v3d_scene *s = v3d_scene_new();
    v3d_camera c = v3d_look_at((v3d_vec3){0,0,3}, origin);
    assert(v3d_scene_add_box(s, 1, unit, red));
    assert(!v3d_frame_set_supersampling(f, 5));
    assert(v3d_frame_set_supersampling(f, 2));
    assert(v3d_frame_render(f, s, &c, NULL) && center(f)[0] > 0);
    v3d_frame_free(f); v3d_scene_free(s);
}

static void test_targets(void) {
    v3d_frame *f = v3d_frame_new(32,32);
    v3d_scene *s = v3d_scene_new();
    v3d_scene_set_background(s, red);
    v3d_camera c = v3d_look_at(unit, origin);
    v3d_pixel_rect vp = {0,0,32,32}, clip = {12,0,10,32};
    assert(v3d_frame_begin(f, &c, black));
    assert(v3d_frame_draw_view(f, s, &c, 0, NULL, vp, &clip));
    v3d_frame_finish(f, 1, 0);
    assert(!v3d_frame_rgb(f)[0] && center(f)[0] > 170);
    v3d_texture *t = v3d_frame_to_texture(f);
    assert(t);
    v3d_frame_free(f); v3d_scene_free(s); v3d_texture_free(t);
}

static void test_hierarchy(void) {
    v3d_scene *s = v3d_scene_new();
    v3d_vec3 p;
    uint32_t parent = 99;
    assert(v3d_scene_add_group(s, 1) && v3d_scene_add_box(s, 2, unit, red));
    assert(v3d_scene_set_parent(s, 2, 1));
    assert(!v3d_scene_set_parent(s, 1, 2));
    assert(v3d_scene_set_transform(s, 1, unit, origin, unit));
    assert(v3d_scene_local_to_world(s, 2, unit, &p) && p.x == 2);
    assert(v3d_scene_world_to_local(s, 2, p, &p) && p.y == 1);
    assert(v3d_scene_remove(s, 1));
    assert(v3d_scene_get_parent(s, 2, &parent) && !parent);
    v3d_scene_free(s);
}

static void test_interpolation(void) {
    v3d_scene *s = v3d_scene_new();
    v3d_keyframe keys[] = {{0, origin, origin, unit}, {1, unit, origin, unit}};
    int32_t easing = V3D_EASE_IN;
    v3d_transform_update t;
    assert(v3d_scene_add_group(s, 1) && v3d_scene_add_group(s, 2));
    assert(v3d_scene_set_animation(s, 1, keys, 2, false));
    assert(v3d_scene_set_interpolation(s, 1, true, &easing, 1));
    assert(v3d_scene_blend_animations(s, 2, 1, 1, 0, 0.5, 0.5));
    assert(v3d_scene_get_transform(s, 2, &t) && t.position.x == 0.125f);
    assert(!v3d_scene_blend_animations(s, 2, 1, 1, 0, 1, 2));
    v3d_scene_free(s);
}

static void test_sampling(void) {
    uint8_t rgb[] = {255,0,0,0,0,255};
    v3d_texture *t = v3d_texture_new(2, 1, rgb, sizeof(rgb));
    v3d_texture *m = v3d_texture_with_sampling(t, V3D_WRAP_MIRROR, V3D_WRAP_CLAMP, V3D_COLOR_SRGB, true);
    assert(v3d_texture_mip_count(m) == 2 && v3d_texture_mip_count(t) == 1);
    assert(!v3d_texture_with_sampling(t, -1, 0, 0, false));
    assert(!v3d_texture_mip_level(m, 2));
    v3d_texture *level = v3d_texture_mip_level(m, 1);
    v3d_texture_free(t); v3d_texture_free(m);
    assert(v3d_texture_mip_count(level) == 1);
    v3d_texture_free(level);
}

static void test_highlights(void) {
    v3d_scene *s = v3d_scene_new();
    v3d_material *m = v3d_material_new(black, false, 0);
    v3d_mesh *mesh = v3d_mesh_box(unit);
    v3d_frame *f = v3d_frame_new(33,33);
    v3d_vec3 eye = {0,0,3}, dir = {0,0,-1};
    v3d_camera c = v3d_look_at(eye, origin);
    assert(v3d_material_set_specular(m, 1, 0.1f));
    assert(!v3d_material_set_specular(m, NAN, 0.5f));
    assert(v3d_scene_add_instance(s, 1, mesh, m));
    assert(!v3d_scene_add_spot_light(s, eye, origin, white, 1, 4, 0, 1, 2));
    assert(v3d_scene_add_spot_light(s, eye, dir, white, 1, 4, 0, 1, 2));
    assert(v3d_frame_render(f, s, &c, NULL) && center(f)[0] > 0);
    assert(v3d_scene_add_point_light_ex(s, eye, red, 1, 10, 0));
    assert(!v3d_scene_add_point_light_ex(s, eye, red, 1, 10, -1));
    v3d_frame_free(f); v3d_scene_free(s); v3d_mesh_free(mesh); v3d_material_free(m);
}

int main(int argc, char **argv) {
    test_highlights();
    test_sampling();
    test_interpolation();
    test_hierarchy();
    test_targets();
    test_supersampling();
    test_debug_views();
    test_orthographic();
    test_mesh_ops();
    test_pixels();
    test_culling();
    test_stats();
    test_terminal();
    if (argc > 1) test_images(argv[1]);
    test_shader();
    test_paths();
    test_grade();
    test_composite();
    test_canvas();
    test_panels();
    test_frustum();
    test_reflections();
    test_colors();
    test_limits();
    test_contexts();
    test_scale();
    test_material_descriptor();
    test_render_options();
    test_object_ids();
    test_models();
    test_shapes();
    test_indexed();
    test_animation();
    test_collision();
    test_camera();
    test_cutout();
    test_resources();
    assert(v3d_abi_major() == V3D_ABI_MAJOR);
    assert(v3d_abi_minor() >= V3D_ABI_MINOR);
    assert(!v3d_frame_new(0, 48));
    assert(v3d_last_error_code() == V3D_INVALID_ARGUMENT);
    assert(strstr(v3d_last_error(), "dimensions"));
    v3d_clear_error();
    assert(v3d_last_error_code() == V3D_OK && !*v3d_last_error());
    assert(!v3d_frame_new(64, 4097));
    v3d_frame *frame = v3d_frame_new(32, 24);
    assert(frame && v3d_frame_resize(frame, 64, 48));
    assert(!v3d_frame_resize(frame, -1, 48));
    assert(v3d_frame_width(frame) == 64 && v3d_frame_height(frame) == 48);
    v3d_camera camera = v3d_look_at((v3d_vec3){0, 0, 4}, origin);
    test_camera_validation(frame);
    test_batch(frame, &camera);
    test_scene(frame, &camera);
    test_immediate(frame, camera);
    v3d_frame_free(frame);
    v3d_frame_free(NULL);
    v3d_scene_free(NULL);
    return 0;
}
