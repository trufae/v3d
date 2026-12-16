module v3d_c

import v3d

#flag @VMODROOT/tests/shared/abi.c

fn C.v3d_test_layout(count &uint) &uint

fn test_record_layouts_match_c_header() {
	mut count := uint(0)
	header := C.v3d_test_layout(&count)
	layout := [
		uint(sizeof(v3d.Blend)),
		__offsetof(v3d.Blend, tint),
		__offsetof(v3d.Blend, opacity),
		__offsetof(v3d.Blend, additive),
		__offsetof(v3d.Blend, ignore_depth),
		uint(sizeof(v3d.Panel)),
		__offsetof(v3d.Panel, center),
		__offsetof(v3d.Panel, width),
		__offsetof(v3d.Panel, height),
		__offsetof(v3d.Panel, right),
		__offsetof(v3d.Panel, up),
		uint(sizeof(CRect)),
		__offsetof(CRect, x),
		__offsetof(CRect, y),
		__offsetof(CRect, width),
		__offsetof(CRect, height),
		uint(sizeof(v3d.MirrorPlane)),
		__offsetof(v3d.MirrorPlane, point),
		__offsetof(v3d.MirrorPlane, normal),
		uint(sizeof(CLimits)),
		__offsetof(CLimits, max_dimension),
		__offsetof(CLimits, max_point_radius),
		__offsetof(CLimits, max_line_radius),
		__offsetof(CLimits, max_subdivisions),
		__offsetof(CLimits, max_grid_cells),
		__offsetof(CLimits, max_capsule_rings),
		__offsetof(CLimits, min_ray_distance),
		uint(sizeof(CMaterialDesc)),
		__offsetof(CMaterialDesc, color),
		__offsetof(CMaterialDesc, texture),
		__offsetof(CMaterialDesc, bump_texture),
		__offsetof(CMaterialDesc, reflection),
		__offsetof(CMaterialDesc, alpha_test),
		__offsetof(CMaterialDesc, opacity),
		__offsetof(CMaterialDesc, bump_strength),
		__offsetof(CMaterialDesc, unlit),
		__offsetof(CMaterialDesc, bilinear),
		__offsetof(CMaterialDesc, no_shadow),
		__offsetof(CMaterialDesc, alpha_blend),
		__offsetof(CMaterialDesc, blend_write_depth),
		uint(sizeof(CRenderOptionsV2)),
		__offsetof(CRenderOptionsV2, exposure),
		__offsetof(CRenderOptionsV2, bloom),
		__offsetof(CRenderOptionsV2, reflections),
		__offsetof(CRenderOptionsV2, bump_mapping),
		__offsetof(CRenderOptionsV2, bilinear_textures),
		__offsetof(CRenderOptionsV2, fog),
		__offsetof(CRenderOptionsV2, shadows),
		__offsetof(CRenderOptionsV2, depth_prepass),
		__offsetof(CRenderOptionsV2, track_triangles),
		uint(sizeof(CTransformUpdate)), __offsetof(CTransformUpdate, id),
		__offsetof(CTransformUpdate, position), __offsetof(CTransformUpdate, rotation),
		__offsetof(CTransformUpdate, scale),
		uint(sizeof(v3d.Aabb)), __offsetof(v3d.Aabb, min), __offsetof(v3d.Aabb, max),
		uint(sizeof(v3d.Collision)), __offsetof(v3d.Collision, object_id), __offsetof(v3d.Collision, fraction),
		__offsetof(v3d.Collision, normal), __offsetof(v3d.Collision, started_inside),
		uint(sizeof(CKeyframe)), __offsetof(CKeyframe, time), __offsetof(CKeyframe, position),
		__offsetof(CKeyframe, rotation), __offsetof(CKeyframe, scale),
		uint(sizeof(v3d.Ray)), __offsetof(v3d.Ray, origin), __offsetof(v3d.Ray, direction),
		uint(sizeof(v3d.RaycastHit)), __offsetof(v3d.RaycastHit, object_id), __offsetof(v3d.RaycastHit, triangle_index),
		__offsetof(v3d.RaycastHit, distance), __offsetof(v3d.RaycastHit, position), __offsetof(v3d.RaycastHit, normal),
		__offsetof(v3d.RaycastHit, u), __offsetof(v3d.RaycastHit, v),
		uint(sizeof(v3d.Vec3)), __offsetof(v3d.Vec3, x), __offsetof(v3d.Vec3, y), __offsetof(v3d.Vec3, z),
		uint(sizeof(v3d.Color)), __offsetof(v3d.Color, r), __offsetof(v3d.Color, g), __offsetof(v3d.Color, b),
		uint(sizeof(v3d.Vertex)), __offsetof(v3d.Vertex, position), __offsetof(v3d.Vertex, normal),
		__offsetof(v3d.Vertex, u), __offsetof(v3d.Vertex, v),
		uint(sizeof(v3d.Triangle)), __offsetof(v3d.Triangle, a), __offsetof(v3d.Triangle, b), __offsetof(v3d.Triangle, c),
		uint(sizeof(CCamera)), __offsetof(CCamera, position), __offsetof(CCamera, target),
		__offsetof(CCamera, up), __offsetof(CCamera, fov), __offsetof(CCamera, near_clip),
		__offsetof(CCamera, far_clip), __offsetof(CCamera, shift_y),
		uint(sizeof(CRenderOptions)), __offsetof(CRenderOptions, exposure),
		__offsetof(CRenderOptions, bloom), __offsetof(CRenderOptions, shadows),
		__offsetof(CRenderOptions, depth_prepass),
		uint(sizeof(v3d.Projection)), __offsetof(v3d.Projection, x), __offsetof(v3d.Projection, y),
		__offsetof(v3d.Projection, depth),
		uint(sizeof(v3d.PixelHit)), __offsetof(v3d.PixelHit, object_id), __offsetof(v3d.PixelHit, depth),
	]
	assert count == uint(layout.len)
	for i, value in layout {
		assert unsafe { header[i] } == value, 'C ABI item ${i}'
	}
}
