# VTK Flight

VTK Flight draws the simulator directly in a resizable VTK canvas.

```sh
r2pm -ci vtk vtk-flight vtk-tender
r2pm -r vtk
```

In the default menu, open **Start → Programs → Other → V3D Flight**.
You can also enter `vtk-flight` in **Start → Run...**. In a custom
`[programs]` list, use `Flight = vtk-flight`.

To build locally, keep a VTK checkout beside this repository or set
`VTK_DIR` to its path. Run these commands from the repository root.

```sh
make -C ../vtk shared
make flight-vtk
make flight-vtk ARGS=--fullscreen
```

Build Flight and VTK Tender for the shared desktop with these commands.

```sh
make vtk-apps
PATH="$PWD/build:$PATH" ../vtk/build/shared/vtk-desktop
```

Keep the executable, its `.vtk-app` metadata, and its `.vtk-plugin.*`
library together on `PATH`.

Open **Help → About** for app details, or run `build/vtk-flight --app-info`.
Open **Graphics → Settings** or press **`,`** to choose a rasterizer. Press
**8** to cycle Braille, ASCII, and half blocks. Press **7** to toggle the
background for Braille or ASCII, or to toggle grayscale for half blocks.
Press **9** to change color depth. Braille and ASCII also offer monochrome.
Press **F11** to toggle fullscreen and **Q** to close the Flight window.
**Ctrl+0** also toggles fullscreen in standalone mode.
See the [flight simulator controls](../../doc/examples.md#flight-simulator).
