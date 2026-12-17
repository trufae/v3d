# r2ai

A single eight-second demoscene loop at 30 fps. The beveled logo spins
above a sine-wave dot field. The outlines in [logo.v](logo.v) follow the
dark variant in [r2ai.svg](https://github.com/radareorg/r2ai/blob/master/doc/images/r2ai.svg)
(© 2024 pancake, [MIT](../../LICENSE)). No fonts or sibling checkout required.

[scene.v](scene.v) draws the animation. The [shared player](../playback/)
handles terminal playback and exports for both r2ai and the radare2 promo.

From the repository root, run `make play-r2ai` for terminal playback.
Use **M** to change mode, **Space** to pause, **Left/Right** to seek,
**H** to hide controls and **Q** to quit.

```sh
make r2ai
./build/r2ai frame 220 build/r2ai.png
PW=480 PH=270 ./build/r2ai sheet build/angles.png 0 1 2 3 4 5 6 7
./examples/r2ai/build.sh
```

The last command needs FFmpeg with libx264 and writes `examples/r2ai/r2ai.mp4`
at 1920×1080. Set `PW` and `PH` to change resolution. For a shorter clip,
pass the first frame, exclusive end frame and output path to the script.
