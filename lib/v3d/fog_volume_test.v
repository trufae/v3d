module v3d

// Check each color channel against full-frame ray tests, including where
// the spheres overlap, cross the eye plane or extend past the frame edges.
fn test_fog_volume_coverage_matches_camera_rays() ! {
	mut frame := new_frame(93, 65)!
	for lens in [Lens{ shift_y: 0.19 }, Lens{ ortho_height: 4, shift_y: -0.13 }] {
		mut camera := Camera{ position: vec3(1, 2, 3), lens: lens }
		camera.turn(0.7, -0.2)
		camera.bank(0.4)
		mut volumes := []FogVolume{}
		offsets := [vec3(-2.2, 0.3, 3), vec3(-0.7, 0.1, 3.5), vec3(1.05, 0, 0.7)]
		colors := [color(1, 0, 0), color(0, 1, 0), color(0, 0, 1)]
		for i, offset in offsets {
			volumes << FogVolume{
				position: camera.position + camera.local_delta(offset)
				color: colors[i]
			}
		}
		frame.begin(camera, Color{})!
		frame.apply_fog_volumes(volumes)
		for y in 0 .. frame.height {
			for x in 0 .. frame.width {
				ray := camera.ray(frame.width, frame.height, x + f32(0.5), y + f32(0.5))!
				pixel := frame.colors[y * frame.width + x]
				channels := [pixel.r, pixel.g, pixel.b]!
				for i, volume in volumes {
					delta := volume.position - ray.origin
					t := delta.dot(ray.direction)
					closest := if t > 0 { delta - ray.direction.scale(t) } else { delta }
					assert (channels[i] > 0) == (closest.length() < volume.radius)
				}
			}
		}
	}
}
