module v3d

// Cache by draw-list slot. IDs may be zero or duplicated. Direct meshes can
// alias caller storage, so keep a snapshot just as the ray cache does.
struct BoundsEntry {
	source    Mesh
	transform Transform
	local     Aabb
	world     Aabb
	valid     bool
}

fn (mut f Frame) object_bounds(index int, obj &Object) ?Aabb {
	old := &f.bounds[index]
	same := old.valid && old.source.same_geometry(&obj.mesh)
	if same && old.transform == obj.transform {
		return old.world
	}
	local := if same { old.local } else { obj.mesh.bounds() or { return none } }
	world := obj.transform.pose().bounds(local)
	f.bounds[index] = BoundsEntry{
		source:    if same {
			old.source
		} else {
			Mesh{ ...obj.mesh, triangles: obj.mesh.triangles.clone() }
		}
		transform: obj.transform
		local:     local
		world:     world
		valid:     true
	}
	return world
}

fn (f &Frame) outside_view(bounds Aabb) bool {
	// Leave room for rounding differences between the box and vertex transforms.
	margin := (bounds.min.abs().max(bounds.max.abs()).max(f.view.eye.abs()) + vec3(1, 1, 1)).scale(0.000002)
	expanded := Aabb{bounds.min - margin, bounds.max + margin}
	if !expanded.min.finite() || !expanded.max.finite() { return false }
	frustum := Frustum{f.view, f.planes}
	return !frustum.intersects(expanded)
}

// set_culling controls object frustum tests (default on) and rejection of
// clockwise faces as seen by the camera (default off). Survives resize.
pub fn (mut f Frame) set_culling(frustum bool, backfaces bool) {
	f.frustum_culling = frustum
	f.backface_culling = backfaces
}
