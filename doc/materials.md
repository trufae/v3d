# Materials and reflections

In V, `Material{}` describes an opaque white surface with lighting, shadow
casting and nearest filtering. Textures, cutouts, reflections and blending
are off. Opacity and bump strength default to one. Use `material.validate()!`
for input from an editor or file. `scene.set_material(id, material)!` validates
before replacing the existing material.

A `Material.shader` is a V function `fn (v3d.Fragment, v3d.Color) v3d.Color`. It receives perspective-correct world position, normal, UV, view depth, and object ID, plus the base color after texture sampling. Return linear RGB. Scene lighting, reflections, and fog follow the shader. `Material.unlit` skips lighting. Colors above 1 can contribute to bloom.

Use `v3d.texture(width, height, rgb)!` to create a texture from packed linear RGB8 pixels. UVs repeat. `Material.filter` defaults to `.nearest` and accepts `.linear` for bilinear filtering. Set `Material.bump` to a `BumpMap{texture: heights, strength: 0.02}` to derive normals from the height texture's red channel. The altered normal reaches the shader, lighting, and reflection. Bump mapping leaves mesh geometry, picking, and collision bounds intact.

Set `Material.reflection` to a `Reflection{strength: 0.4}` to blend in the equirectangular `Scene.environment` texture. The map is centered on −Z and starts at +Y on the top row. Use `mode: .scene` to trace a single bounce against scene meshes, including objects outside the camera view. A missed ray samples the environment or the scene background. Environment-only reflections are cheaper for complex scenes.

For a flat mirror or floor, set `Scene.mirror` to a world-space `MirrorPlane` and use `mode: .planar` on surfaces that lie on that plane. V3D renders a single reflected view, clips geometry at the mirror plane, and blends that view into the surface. `MirrorPlane{}` uses the horizontal plane at Y=0.

## Reusing ray geometry

Reuse a frame across draws. It caches transformed triangles for reflections
and shadows by object slot, reusing unchanged meshes and transforms. Changing
a light, blocker setting or world geometry refreshes the shadow tree. Reuse
indexed meshes to avoid comparing triangle arrays on each draw. A draw with
neither scene reflections nor shadows releases the cache.

## Translucent surfaces

Set `Material.opacity` below 1 or enable `alpha_blend` to blend mesh
fragments with the underlying color. Alpha combines opacity and texture
coverage. In C use `v3d_material_set_blend(material, opacity, write_depth)`.
The default preserves opaque depth and picking. Set `blend_write_depth`
to record the nearest contributing surface instead. Zero coverage is skipped.

Each scene draw sorts blended triangles by centroid depth after opaque
geometry. Intersecting triangles may need to be split for correct ordering.
Submit immediate triangles manually from back to front. Shadow and reflection
rays still treat nonzero coverage as solid after the alpha test.
