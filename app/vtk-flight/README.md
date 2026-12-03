# VTK Flight

VTK Flight runs the existing terminal flight simulator inside a resizable VTK
window. Keep a VTK checkout with fullscreen support beside this repository, or
set `VTK_DIR` to its path. Run these commands from the repository root.

```sh
make flight-vtk
make flight-vtk ARGS=--fullscreen
```

Press **F11** or **Ctrl+0** to toggle fullscreen. Use F11 if your terminal does
not report modified digits. Press **Q** to quit. The full control list is in the
[flight simulator documentation](../../doc/examples.md#flight-simulator).
