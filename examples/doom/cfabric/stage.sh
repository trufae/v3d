#!/bin/sh
set -eu

# CFabric loads siblings of main.c.v. Stage only the console sources, with
# the project imports and @VMODROOT/examples/doom/wad/host.h in reach.
stage=$1
vit=$2
shift 2
mkdir -p "$stage/wad" "$stage/term/ui"
touch "$stage/v.mod"
ln -s "$vit" "$stage/vit"
ln -s "$PWD/../../lib/v3d" "$stage/v3d"
ln -s "$PWD/../../examples" "$stage/examples"
cp cfabric/entry.v "$@" "$stage/wad/"

# Adapt a private copy of term.ui. CFabric reserves init for module startup
# and takes the address of a temporary for &ctx.read_buf.len.
term=${VLIBROOT:-${VROOT:-$("${V:-v}" env VROOT)}/vlib}/term
cp "$term"/*.v "$stage/term/"
cp "$term"/ui/*.v "$stage/term/ui/"
sed -e 's/^pub fn init(/pub fn new_context(/' \
	-e '/fn (mut ctx Context) resize_arr(/,/^}/ {
		/mut l := unsafe { &ctx.read_buf.len }/d
		s/\*l = size/ctx.read_buf.len = size/
		/_ = l$/d
	}' "$term/ui/input_nix.c.v" > "$stage/term/ui/input_nix.c.v"
terminal=terminal_notd_v3d_doom_vtk.v
sed 's/tui.init(/tui.new_context(/' "wad/$terminal" > "$stage/wad/$terminal"

# Darwin's signal macros need typed pointers. Use the libc functions.
cp cfabric/cfabric_signal.h "$stage/"
sed 's|^#include <signal.h>|#include "@VMODROOT/cfabric_signal.h"|' \
	"$term/ui/termios_nix.c.v" > "$stage/term/ui/termios_nix.c.v"
