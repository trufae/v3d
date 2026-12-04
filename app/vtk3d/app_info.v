module main

import v.vmod

$if vtk3d_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

const project_manifest = vmod.decode(@VMOD_FILE) or { vmod.Manifest{ version: 'unknown' } }

const app_info = vtk.AppInfo{
	name:        'VTK3D'
	version:     project_manifest.version
	icon:        '◇'
	description: 'Create and edit 3D scenes in the terminal'
	category:    'graphics'
	author:      project_manifest.author
	licenses:    project_manifest.license
}
