# VTK Flight

VTK Flight draws the simulator directly in a resizable VTK canvas. Keep a
VTK checkout beside this repository or set `VTK_DIR` to its path. Use a VTK
build with the C timer API and desktop plugin discovery. Run these commands
from the repository root.

```sh
make -C ../vtk shared
make flight-vtk
make flight-vtk ARGS=--fullscreen
```

To build Flight and VTK3D for the shared desktop, run:

```sh
make vtk-apps
PATH="$PWD/build:$PATH" ../vtk/build/shared/vtk-desktop
```

In the default menu, open **Start → Programs → Other → V3D Flight**.
You can also enter `vtk-flight` in **Start → Run...**. In a custom
`[programs]` list, use `Flight = vtk-flight`. Keep the executable, its
`.vtk-app` metadata, and its `.vtk-plugin.*` library together on `PATH`.

Open **Help → About** for app details, or run `build/vtk-flight --app-info`.
Press **F11** to toggle fullscreen and **Q** to close the Flight window.
**Ctrl+0** also toggles fullscreen in standalone mode.
See the [flight simulator controls](../../doc/examples.md#flight-simulator).
