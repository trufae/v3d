# VTK Flight

VTK Flight runs the existing terminal flight simulator inside a resizable VTK
window. Keep a VTK checkout with fullscreen support beside this repository, or
set `VTK_DIR` to its path. Run these commands from the repository root.

```sh
make flight-vtk
make flight-vtk ARGS=--fullscreen
```

Keep `vtk-flight`, `flight`, and the generated `vtk-flight.vtk-app` together
in a directory on `PATH`. VTK Desktop lists the game under **Start → Other**.
The standalone window shows its details in **Help → About**. Run
`build/vtk-flight --app-info` to print the same metadata.
The `--fullscreen` flag applies to
standalone launches. Press **F11** to toggle fullscreen or **Ctrl+0** in a
standalone window if your terminal reports modified digits. Press **Q** to quit.
See the [flight simulator controls](../../doc/examples.md#flight-simulator).
