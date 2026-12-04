module main

import v.vmod

$if vtk_tender_shared ? {
	import vtkshared as vtk
} $else {
	import vtk
}

const project_manifest = vmod.decode(@VMOD_FILE) or { vmod.Manifest{ version: 'unknown' } }

const app_info = vtk.AppInfo{
	name:        'VTK Tender'
	version:     project_manifest.version
	icon:        '◇'
	description: 'The terminal Blender for 3D modeling and scene editing'
	category:    'graphics'
	author:      project_manifest.author
	licenses:    project_manifest.license
}
