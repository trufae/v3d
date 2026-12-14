module main

import math
import v3d

const smoke_lifetime = 25
const max_smoke_volumes = 9

struct SmokePuff {
	position v3d.Vec3
	drift    v3d.Vec3
	born     int
}

fn liquid_flat(name string) bool {
	return name in ['FLAT14', 'FLOOR1_1'] || name.starts_with('NUKAGE')
		|| name.starts_with('FWATER') || name.starts_with('SWATER')
		|| name.starts_with('LAVA') || name.starts_with('BLOOD')
}

fn floor_reflectivity(name string) f32 {
	if liquid_flat(name) {
		return 0.48
	}
	return match name {
		'FLAT18', 'FLAT20' { f32(0.26) }
		'FLOOR4_8' { f32(0.14) }
		else { f32(0) }
	}
}

fn (renderer &DoomRenderer) floor_mirror(frustum &v3d.Frustum) ?v3d.MirrorPlane {
	if !renderer.settings.reflections {
		return none
	}
	eye := renderer.camera.position
	mut nearest := f32(math.max_f32)
	mut mirror := ?v3d.MirrorPlane(none)
	for i, sector in renderer.level.sectors {
		strength := floor_reflectivity(sector.floorpic)
		mesh := &renderer.geometry.meshes[i]
		low, high := mesh.low, v3d.vec3(mesh.high.x, mesh.low.y, mesh.high.z)
		if strength == 0 || mesh.subsectors.len == 0 || eye.y - low.y < 0.08
			|| !frustum.intersects(v3d.aabb(low, high)) {
			continue
		}
		delta := eye - v3d.vec3(f32(math.clamp(eye.x, low.x, high.x)), low.y,
			f32(math.clamp(eye.z, low.z, high.z)))
		// Prefer a nearby pool over a dry floor with a faint sheen.
		score := (9 + delta.dot(delta)) / (strength * strength)
		if score < nearest {
			nearest = score
			mirror = v3d.MirrorPlane{ point: low }
		}
	}
	return mirror
}

fn reflected_in_view(bounds v3d.Aabb, frustum &v3d.Frustum, mirror ?v3d.MirrorPlane) bool {
	plane := mirror or { return false }
	height := plane.point.y
	if bounds.max.y <= height {
		return false
	}
	low := v3d.vec3(bounds.min.x, 2 * height - bounds.max.y, bounds.min.z)
	high := v3d.vec3(bounds.max.x, 2 * height - math.max(bounds.min.y, height), bounds.max.z)
	return frustum.intersects(v3d.aabb(low, high))
}

fn (mut renderer DoomRenderer) advance_smoke(tic int, flash PlayerSprite) {
	renderer.muzzle_smoke = renderer.muzzle_smoke.filter(tic - it.born < smoke_lifetime)
	if renderer.player_sprites[1].name != '' && renderer.player_sprites[1] != flash {
		camera := renderer.camera_for(renderer.frame.width, renderer.frame.height)
		renderer.muzzle_smoke << SmokePuff{
			position: camera.position + camera.forward().scale(0.9) - camera.up().scale(0.15)
			drift:    camera.forward().scale(0.75)
			born:     tic
		}
	}
	if tic / 2 != renderer.level_time / 2
		&& (renderer.muzzle_smoke.len > 0 || renderer.scene.fog_volumes.len > 0) {
		renderer.refresh()
	}
}

fn (renderer &DoomRenderer) smoke_volumes(frustum &v3d.Frustum) []v3d.FogVolume {
	if !renderer.settings.smoke {
		return []
	}
	tic := renderer.level_time
	mut volumes := []v3d.FogVolume{cap: max_smoke_volumes}
	for puff in renderer.muzzle_smoke {
		age := f32(tic - puff.born) / smoke_lifetime
		volumes << v3d.FogVolume{
			position:   puff.position + puff.drift.scale(age) + v3d.vec3(0, age * 0.45, 0)
			radius:     0.14 + 0.53 * age
			density:    0.98 * (1 - age) * (1 - age)
			color:      v3d.color(0.37, 0.32, 0.26)
			soft_edges: true
		}
	}
	mut nearby := []v3d.FogVolume{}
	phase := f32(tic / 2) * 0.09
	for i, sector in renderer.level.sectors {
		if !liquid_flat(sector.floorpic) {
			continue
		}
		mesh := &renderer.geometry.meshes[i]
		if mesh.subsectors.len == 0 || !frustum.intersects(v3d.aabb(mesh.low, mesh.high)) {
			continue
		}
		span := mesh.high - mesh.low
		radius := math.min(f32(1.35), math.min(span.x, span.z) * 0.32)
		if radius < 0.22 || span.y < radius {
			continue
		}
		center := (mesh.low + mesh.high).scale(0.5)
		for wisp in 0 .. 2 {
			wave := phase + f32(i) * 2.4 + f32(wisp) * 2.6
			nearby << v3d.FogVolume{
				position:   v3d.vec3(center.x + math.sinf(wave) * radius * 0.75,
					mesh.low.y + radius * (0.32 + f32(wisp) * 0.45),
					center.z + math.cosf(wave * 0.63) * radius * 0.75)
				radius:     radius * (1 - f32(wisp) * 0.3)
				density:    0.33 + 0.055 * math.cosf(wave)
				color:      v3d.color(0.17, 0.25, 0.34)
				soft_edges: true
			}
		}
	}
	for thing in renderer.things {
		if thing.name.len < 4 || thing.name[..4] !in ['PUFF', 'BEXP', 'MISL', 'TRED', 'TBLU', 'TGRN',
			'SMRT', 'SMBT', 'SMGT', 'CBRA'] {
			continue
		}
		point := world(thing.x, thing.y, thing.z + thing.sprite.top)
		radius := f32(0.42) + 0.11 * math.sinf(phase + point.x)
		nearby << v3d.FogVolume{
			position:   point + v3d.vec3(math.sinf(phase + point.z) * 0.18, 0.18, 0)
			radius:     radius
			density:    0.5
			color:      v3d.color(0.23, 0.22, 0.21)
			soft_edges: true
		}
	}
	eye := renderer.camera.position
	nearby.sort_with_compare(fn [eye] (a &v3d.FogVolume, b &v3d.FogVolume) int {
		da, db := a.position - eye, b.position - eye
		delta := da.dot(da) - db.dot(db)
		return if delta < 0 {
			-1
		} else if delta > 0 {
			1
		} else {
			0
		}
	})
	for volume in nearby {
		if volumes.len >= max_smoke_volumes {
			break
		}
		r := v3d.vec3(volume.radius, volume.radius, volume.radius)
		if frustum.intersects(v3d.aabb(volume.position - r, volume.position + r)) {
			volumes << volume
		}
	}
	return volumes
}
