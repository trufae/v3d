# VTK Flight

VTK Flight runs the existing terminal flight simulator inside a resizable VTK
window. Keep a VTK checkout with fullscreen support beside this repository, or
set `VTK_DIR` to its path. Run these commands from the repository root.

```sh
make flight-vtk
make flight-vtk ARGS=--fullscreen
```

If `vtk-flight` is on `PATH` when VTK Desktop starts, **Start → Programs → Flight**
opens the game in a Desktop terminal window. The `--fullscreen` flag applies to
standalone launches. Press **F11** to toggle fullscreen or **Ctrl+0** in a
standalone window if your terminal reports modified digits. Press **Q** to quit.
See the [flight simulator controls](../../doc/examples.md#flight-simulator).
