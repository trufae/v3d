# VTK Tender

VTK Tender is a terminal scene editor with a perspective viewport, an outliner, and Properties and Render tabs. V3D renders the scene into an RGB framebuffer. The VTK canvas can display it as half blocks, Braille, or ASCII characters.

## Run

If you installed the previous `vtk3d` package, run `r2pm -u vtk3d` before
installing `vtk-tender`.

```sh
r2pm -ci vtk vtk-flight vtk-tender
r2pm -r vtk
```

Open **Start → Programs → Graphics → VTK Tender**, or enter `vtk-tender` with
an optional scene path in **Start → Run...**. For a standalone editor,
run `r2pm -r vtk-tender`.

Keep the `vtk` checkout next to `v3d` or set `VTK_DIR` to its path. No V package installation is needed. Use a terminal with truecolor, Unicode, and SGR mouse support. Run from the repository root.

```sh
make -C app/vtk-tender run
make -C app/vtk-tender run ARGS=/path/to/scene.vtk3d
make -C app/vtk-tender check
```

The experimental CFabric target compiles the standalone editor directly from
V source and writes `build/standalone/vtk-tender-cfabric`.

```sh
make -C app/vtk-tender cfabric
```

Set `CFABRIC` to select a build of CFabric with V frontend support. If the
compiler cannot find the V standard library, set `VROOT` to the V checkout
or `VLIBROOT` to its `vlib` directory.

Use these commands to build against the library from VTK's `make shared`.

```sh
make -C ../vtk shared
make -C app/vtk-tender shared
make -C app/vtk-tender run-shared ARGS=/path/to/scene.vtk3d
```

The second command builds `build/vtk-tender`. With VTK installed through
r2pm, use `r2pm -r make -C app/vtk-tender shared` to link the installed
library. Set `VTK_LIB_DIR` to select a different library directory and
`VTK_INCLUDE_DIR` to select the directory containing `vtk.h`. The shared
build requires VTK's AppInfo C exports.

Open **Help → About** in any VTK Tender window to see the app details.
Run `build/standalone/vtk-tender --app-info` or `build/vtk-tender --app-info`
to print the same metadata without opening the editor.

To open a local build in VTK Desktop, put the build directory on `PATH`.

```sh
make -C ../vtk shared
make -C app/vtk-tender plugin
PATH="$PWD/build:$PATH" ../vtk/build/shared/vtk-desktop
```

If you have a custom `[programs]` list, add an entry like this.

```ini
[programs]
Tender = vtk-tender "/path/to/scene.vtk3d"
Calculator = vtk-calc
```

Relative scene paths are resolved from the desktop's working directory.
For an explicit `@plugin` entry, use the path to the
`vtk-tender.vtk-plugin.*` library.

The editor opens with a cube, a checker-textured sphere, a point light, and a ground plane. Use **File → New** for a blank scene. The **Add** menu includes cubes, spheres, prisms and pyramids with 3–64 base sides, tori, planes, point lights, and fog points. Click an object in the viewport or outliner, then click a property to edit it. Mesh properties include location, Euler rotation in degrees, separate X/Y/Z scale, base color, and a checker or image texture. Location and axes follow the parent when the object is grouped. Imported textures support PNG, JPEG, BMP, and other formats recognized by `stbi`, up to 16 MiB and 2048 × 2048 pixels. Texture RGB is multiplied by the object's base color.

| Input | Action |
| --- | --- |
| `Q`, `W`, `E`, `R` | Select, move, rotate, or scale. In Scale mode, press `X`, `Y`, or `Z` to constrain the drag to one local axis. Press it again for all three. |
| Left drag in Select mode or over empty space | Orbit the viewport camera |
| `Alt` + left drag, or arrow keys | Orbit from any tool |
| `Shift` + left drag | Pan the camera |
| Wheel or `+` / `-` | Zoom in the viewport. The wheel scrolls the sidebar when needed. |
| `1`, `2`, `3` | Add a cube, sphere, or point light |
| `4`, `5`, `6`, `7` | Select objects, triangles, edges, or vertices |
| `T` | Extrude the selected triangle along its local face normal |
| `Ctrl` + click, `Ctrl+G`, `Ctrl+U` | Select multiple objects, group siblings, or ungroup the active group |
| `[` / `]`, `Delete` | Cycle selection or delete the selected object |
| `F`, `Home` | Frame the selection or reset the view |
| `P`, `G` | Switch Properties and Render tabs or toggle the grid |
| `Ctrl+Z`, `Ctrl+Y` | Undo or redo a scene edit. `Ctrl+Shift+Z` also redoes where the terminal reports it. |
| `Ctrl+X`, `Ctrl+C`, `Ctrl+V` | Cut, copy, or paste objects and groups |
| `F10` | Open the menubar |

## Edit history and clipboard

**Edit → History** shows the last 64 scene edits, including edits available to redo. Choose a row to undo or redo through that edit. A continuous drag counts as one step, and undoing back to the saved state clears the unsaved marker. Opening or creating a scene starts a new history.

Cut and copy in Object Selection mode (`4`). Copied groups include their descendants and textures. Paste preserves the objects' world placement and assigns fresh IDs. The clipboard works across scene changes in the same VTK Tender session.

## Modeling

In Triangle, Edge, or Vertex mode, click the visible part of a mesh to select a component. Edge and vertex selection choose the nearest edge or vertex on the clicked triangle. Use the Move tool to drag the component in the view plane. Shared vertices move together across their adjoining triangles. To extrude, select a triangle, press `T`, and enter a signed distance.

For a Boolean, Ctrl-click exactly two closed meshes with outward-facing triangles. The most recently selected mesh is **A**, which determines the material and which way **Difference** cuts. Pick **Union**, **Difference**, or **Intersection** in the **Mesh** menu. The result appears as a separate editable mesh. The source meshes are hidden and can be restored with **Visible** in Properties. Boolean inputs should be watertight and free of self-intersections.

Group members can include other groups. Select a group in the outliner to transform its members together, or select a member to edit it individually. Ungroup preserves world-space geometry, including the result of combining rotation with per-axis scale.

## Rendering

Use the **Render** tab or menu to switch between lit and unlit shading and set shadows, fog, ambient light, background color, exposure, bloom, texture filtering, and viewport guides. **Display** offers color and grayscale half blocks, plus Braille and ASCII with foreground and background colors, foreground color only, or monochrome. **Color depth** selects truecolor or ANSI 256 colors for modes that use color. The viewport applies changes immediately and saves both choices with the scene. Scroll the sidebar to reach additional settings.

Point lights cast hard shadows onto visible geometry when **Shadows** and **Lit** shading are enabled. Add a plane below your meshes as a shadow receiver in earlier scenes. Fog points have a position, color, radius, and density. They create local spherical fog that can cover a surface or the background.

## Scene and geometry files

**File → Save** writes a versioned `.vtk3d` JSON file with meshes, hierarchy, transforms, materials, lights, fog points, the viewport camera, and render settings. Version 1 scenes open with their uniform scales preserved. Imported image data is embedded so the saved scene can move between machines. Use **File → Open** or pass the scene path on startup.

**Export Object Bundle** saves the selected objects or groups in `.vtk3obj` with their editable geometry, materials and embedded textures. **Import Object** adds a bundle to the current scene with fresh IDs. It also reads Wavefront `.obj` files, including polygon faces and negative indices. **Export Wavefront OBJ** writes the selected meshes as world-space geometry with normals and UVs. Use an object bundle to preserve the VTK Tender material and group data.

**File → Export Geometry CSV** writes one row per triangle corner for each visible mesh. Group by `object_id` and `triangle`, then read corners `0`, `1`, and `2` in winding order. `x,y,z` and `nx,ny,nz` are world-space positions and normals in v3d's Y-up coordinates. `u,v` are texture coordinates. `red,green,blue` are base color channels in the range 0–255. `texture` contains an image basename, `Checker`, or an empty field. Use the `.vtk3d` file to retrieve image payloads, lights, and render settings.
