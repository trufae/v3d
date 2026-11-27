module demo

import math
import v3d

pub fn camera() v3d.Camera {
	return v3d.look_at(v3d.vec3(0.16, 3.15, 8.1), v3d.vec3(0, 0.56, 0), v3d.Lens{ fov: 43 })
}

pub fn scene() !v3d.Scene {
	icing_color, icing_height := icing()!
	background := v3d.color(0.026, 0.035, 0.056)
	pastry := donut()
	pot := teapot()
	donut_pose := v3d.Transform{ position: v3d.vec3(-2.62, 0.83, 0.08), rotation: v3d.vec3(0.62, 0, 0.13) }
	pot_pose := v3d.Transform{ position: v3d.vec3(-0.12, 0, -0.48), rotation: v3d.vec3(0, -0.32, 0) }
	mut gallery := v3d.Scene{
		background:  background
		fog:         v3d.Fog{ color: background, density: 0.06 }
		environment: studio()!
		mirror:      v3d.MirrorPlane{}
		lights:      [v3d.Light{ direction: v3d.vec3(-1.5, 3, 2), intensity: 1.4 }, v3d.Light{
			kind:      .point
			position:  v3d.vec3(2, 2.3, -1.7)
			color:     v3d.color(0.55, 0.78, 1)
			intensity: 1.3
			range:     5
		}]
		objects:     [
			v3d.Object{
				id:        2
				mesh:      pastry
				transform: donut_pose
				material:  v3d.Material{
					texture:    icing_color
					filter:     .linear
					bump:       v3d.BumpMap{ texture: icing_height, strength: 0.015 }
					reflection: v3d.Reflection{ strength: 0.08 }
				}
				animation: rotate(donut_pose, 7)!
				collider:  pastry.bounds()
			},
			v3d.Object{
				id:        3
				mesh:      pot
				transform: pot_pose
				material:  v3d.Material{
					color:      v3d.color(0.055, 0.36, 0.56)
					reflection: v3d.Reflection{ strength: 0.3 }
				}
				animation: rotate(pot_pose, 12)!
				collider:  pot.bounds()
			},
			boing_ball()!,
		]
	}
	gallery.objects << fog_columns()
	gallery.objects << checker_floor()
	return gallery
}

fn fog_columns() []v3d.Object {
	size := v3d.vec3(0.55, 3.2, 0.55)
	mesh := v3d.box(size)
	bounds := mesh.bounds()
	material := v3d.Material{ color: v3d.color(0.92, 0.92, 0.92) }
	mut columns := []v3d.Object{cap: 6}
	for z in [f32(-3.2), -8, -13] {
		for x in [f32(-4.4), 4.4] {
			columns << v3d.Object{
				id:        u32(5 + columns.len)
				mesh:      mesh
				material:  material
				collider:  bounds
				transform: v3d.Transform{ position: v3d.vec3(x, size.y * 0.5, z) }
			}
		}
	}
	return columns
}

fn rotate(start v3d.Transform, seconds f64) !v3d.Animation {
	return v3d.animation([v3d.Keyframe{ time: 0, transform: start }, v3d.Keyframe{
		time:      seconds
		transform: v3d.Transform{
			...start
			rotation: start.rotation + v3d.vec3(0, f32(2 * math.pi), 0)
		}
	}], true)
}
