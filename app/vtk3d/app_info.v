module main

import v.vmod

$if vtk3d_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

const app_info = vtk.AppInfo{
	name:        'VTK3D'
	version:     project_version()
	icon:        '◇'
	description: 'Create and edit 3D scenes in the terminal'
	category:    'graphics'
}

fn project_version() string {
	manifest := vmod.decode(@VMOD_FILE) or { return 'unknown' }
	return manifest.version
}
