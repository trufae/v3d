V ?= v
VFLAGS ?= -prod
FRAMES ?= 344
SNAPSHOT ?= build/relay-drift.png
PKG_CONFIG ?= pkg-config
REFERENCE_ARGS ?=
WAD_ARGS ?=
WAD_JUMP ?= 1
# Doom shows the title screen and demos unless it is told to start a level.
WAD_START ?= -warp 1 1
WAD_SNAPSHOT ?= $(BUILD)/doom-scene.png
WAD_FRAMEBUFFER ?= $(BUILD)/doom-framebuffer.png

ROOT := ../..
BUILD := build
EXAMPLE := examples/doom
VTK_DIR ?= $(if $(wildcard $(ROOT)/vtk/v.mod),$(ROOT)/vtk,$(ROOT)/../vtk)
SOURCES := $(wildcard *.v $(ROOT)/lib/v3d/*.v $(ROOT)/lib/v3d/image/*.v) \
	$(ROOT)/v3d/alias.v $(ROOT)/v.mod Makefile
WINDOW_SOURCES := $(wildcard $(ROOT)/lib/v3d/ggframe/*.v)
VIT_DIR ?= $(firstword $(wildcard $(ROOT)/vit $(ROOT)/../vit $(HOME)/.vmodules/vit) $(ROOT)/../vit)
TERMINAL_SOURCES := $(wildcard $(VIT_DIR)/*.v $(VIT_DIR)/v.mod $(ROOT)/examples/termkeys/*.v)

ANSI_REV := a4db9215283af4ed5587f24b89cb6cd5480e0c7a
ANSI_ROOT := ansi-doom-$(ANSI_REV)
ANSI_DIR := $(BUILD)/$(ANSI_ROOT)
ifeq ($(WAD_JUMP),0)
WAD_APP := $(BUILD)/v3d-doom-no-jump
WAD_STATE := $(BUILD)/wad-state-no-jump.o
WAD_SUFFIX := -no-jump
WAD_VFLAGS := -d v3d_doom_no_jump
WAD_CFLAGS := -DV3D_DOOM_NO_JUMP
else
WAD_APP := $(BUILD)/v3d-doom
WAD_STATE := $(BUILD)/wad-state.o
endif
WAD_OBJECTS := $(BUILD)/ansi-doom.o $(WAD_STATE)
WAD_SOURCES := $(wildcard wad/*.v wad/*.h) $(SOURCES)
WAD_INCLUDES = -I"$(abspath $(ANSI_DIR)/upstream/src)"
WAD_LINK = $(foreach object,$(WAD_OBJECTS),"$(abspath $(object))")
WAD := $(BUILD)/doom1.wad
IWAD ?= $(WAD)
WAD_SHA256 := 1d7d43be501e67d927e415e0b8f3e29c3bf33075e859721816f652a526cac771

.DEFAULT_GOAL := all
.DELETE_ON_ERROR:
.PHONY: all run bench snapshot check reference reference-wad run-reference run-wad \
	run-wad-window run-wad-blit wad-snapshot wad-blit-snapshot vtk-doom doom-vtk

include $(ROOT)/app/vtk.mk

VTK_APP = $(ROOT)/build/vtk-doom$(WAD_SUFFIX)$(VTK_EXE_EXT)
VTK_WAD := $(ROOT)/build/doom1.wad

all: $(BUILD)/relay-drift

$(BUILD):
	mkdir -p "$@"

$(BUILD)/relay-drift: $(SOURCES) | $(BUILD)
	cd "$(ROOT)" && $(V) $(VFLAGS) -o "$(EXAMPLE)/$@" "$(EXAMPLE)"

$(BUILD)/relay-drift-window: $(SOURCES) $(WINDOW_SOURCES) | $(BUILD)
	cd "$(ROOT)" && $(V) $(VFLAGS) -d v3d_doom_window -o "$(EXAMPLE)/$@" "$(EXAMPLE)"

run: $(BUILD)/relay-drift-window
	"./$<" --play

bench: $(BUILD)/relay-drift
	"./$<" --bench "$(FRAMES)"

snapshot: $(BUILD)/relay-drift
	"./$<" --snapshot "$(SNAPSHOT)"

check:
	cd "$(ROOT)" && $(V) test "$(EXAMPLE)"

reference-wad: $(WAD)

$(WAD): | $(BUILD)
	curl -fLsS --retry 2 -o "$@.tmp" "https://raw.githubusercontent.com/GroundUpCoder/ansi-doom/$(ANSI_REV)/doom1.wad"
	printf '%s  %s\n' "$(WAD_SHA256)" "$@.tmp" | shasum -a 256 -c -
	mv "$@.tmp" "$@"

$(BUILD)/$(ANSI_ROOT).tar.gz: | $(BUILD)
	curl -fLsS --retry 2 -o "$@.tmp" "https://codeload.github.com/GroundUpCoder/ansi-doom/tar.gz/$(ANSI_REV)"
	mv "$@.tmp" "$@"

$(ANSI_DIR)/.extracted: $(BUILD)/$(ANSI_ROOT).tar.gz
	tar -xzf "$<" -C "$(BUILD)" "$(ANSI_ROOT)/doom.c" "$(ANSI_ROOT)/LICENSE" \
		"$(ANSI_ROOT)/README.md" "$(ANSI_ROOT)/upstream/src" "$(ANSI_ROOT)/upstream/test/dg_sdl.c"
	touch "$@"

$(BUILD)/ansi-doom: $(ANSI_DIR)/.extracted Makefile
	$(PKG_CONFIG) --exists sdl3
	$(CC) -std=c99 -O2 $(CFLAGS) -I"$(ANSI_DIR)/upstream/src" \
		"$(ANSI_DIR)/doom.c" "$(ANSI_DIR)/upstream/test/dg_sdl.c" \
		`$(PKG_CONFIG) --cflags --libs sdl3` $(LDFLAGS) -o "$@"

$(BUILD)/ansi-doom.o: $(ANSI_DIR)/.extracted Makefile
	$(CC) -std=c99 -O2 $(CFLAGS) -Dmain=ansi_doom_main -c "$(ANSI_DIR)/doom.c" -o "$@"

$(WAD_STATE): wad/state.c wad/host.h $(ANSI_DIR)/.extracted Makefile
	$(CC) -std=c99 -O2 $(CFLAGS) $(WAD_CFLAGS) -I"$(ANSI_DIR)/upstream/src" -c "$<" -o "$@"

$(WAD_APP): $(WAD_OBJECTS) $(WAD_SOURCES) $(WINDOW_SOURCES) $(TERMINAL_SOURCES)
	cd "$(ROOT)" && $(V) $(VFLAGS) $(WAD_VFLAGS) -enable-globals \
		-cflags '$(WAD_INCLUDES)' -ldflags '$(WAD_LINK)' \
		-o "$(EXAMPLE)/$@" "$(EXAMPLE)/wad"

vtk-doom: $(VTK_APP).vtk-app
ifeq ($(IWAD),$(WAD))
vtk-doom: $(VTK_WAD)
endif

$(VTK_APP): $(WAD_OBJECTS) $(WAD_SOURCES) $(ROOT)/app/vtk.mk $(VTK_SHARED_INPUTS) | shared-toolkit
	@mkdir -p "$(@D)"
	cd "$(ROOT)" && $(V) $(VFLAGS) $(WAD_VFLAGS) -cc "$(CC)" -enable-globals -d v3d_doom_vtk \
		-cflags '$(WAD_INCLUDES) $(VTK_CFLAGS)' -ldflags '$(WAD_LINK) $(VTK_LINK)' \
		-o "$(abspath $@)" "$(EXAMPLE)/wad"

$(VTK_WAD): $(WAD)
	@mkdir -p "$(@D)"
	cp "$<" "$@.tmp"
	mv "$@.tmp" "$@"

doom-vtk: vtk-doom $(IWAD)
	cd "$(BUILD)" && $(VTK_RUN_ENV) "$(abspath $(VTK_APP))" \
		-iwad "$(abspath $(IWAD))" $(WAD_START) $(WAD_ARGS) $(ARGS)

run-wad: $(WAD_APP) $(IWAD)
	cd "$(BUILD)" && ./$(notdir $<) -iwad "$(abspath $(IWAD))" $(WAD_START) $(WAD_ARGS)

run-wad-window: $(WAD_APP) $(IWAD)
	cd "$(BUILD)" && ./$(notdir $<) --window -iwad "$(abspath $(IWAD))" $(WAD_START) $(WAD_ARGS)

run-wad-blit: $(WAD_APP) $(IWAD)
	cd "$(BUILD)" && ./$(notdir $<) --blit -iwad "$(abspath $(IWAD))" $(WAD_START) $(WAD_ARGS)

wad-snapshot: $(WAD_APP) $(IWAD)
	cd "$(BUILD)" && ./$(notdir $<) --snapshot "$(abspath $(WAD_SNAPSHOT))" \
		-iwad "$(abspath $(IWAD))" -warp 1 1 $(WAD_ARGS)

wad-blit-snapshot: $(WAD_APP) $(IWAD)
	cd "$(BUILD)" && ./$(notdir $<) --blit-snapshot "$(abspath $(WAD_FRAMEBUFFER))" \
		-iwad "$(abspath $(IWAD))" -warp 1 1 $(WAD_ARGS)

reference: $(BUILD)/ansi-doom $(WAD)

run-reference: reference
	cd "$(BUILD)" && ./ansi-doom -iwad doom1.wad $(REFERENCE_ARGS)
