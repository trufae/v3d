V ?= v
CFABRIC ?= cfabric
VFLAGS ?= -prod
FRAMES ?= 344
SNAPSHOT ?= build/relay-drift.png
WAD_ARGS ?=
WAD_JUMP ?= 1
EDGES ?= direct
ifneq ($(filter $(EDGES),direct step fixed),$(EDGES))
$(error EDGES must be direct, step or fixed)
endif
# Doom shows the title screen and demos unless it is told to start a level.
WAD_START ?= -warp 1 1
WAD_SNAPSHOT ?= $(BUILD)/doom-scene.png

ROOT := ../..
BUILD := build
EXAMPLE := examples/doom
VTK_DIR ?= $(if $(wildcard $(ROOT)/vtk/v.mod),$(ROOT)/vtk,$(ROOT)/../vtk)
SOURCES := $(wildcard *.v $(ROOT)/lib/v3d/*.v $(ROOT)/lib/v3d/image/*.v) \
	$(ROOT)/v3d/alias.v $(ROOT)/v.mod Makefile
WINDOW_SOURCES := $(wildcard $(ROOT)/lib/v3d/ggframe/*.v)
include $(ROOT)/app/vit.mk
TERMINAL_SOURCES := $(VIT_SOURCES) $(wildcard $(ROOT)/examples/termkeys/*.v)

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
WAD_APPS := $(WAD_APP) $(WAD_APP)-step $(WAD_APP)-fixed
WAD_RUN := $(WAD_APP)$(if $(filter-out direct,$(EDGES)),-$(EDGES))
WAD_SOURCES := $(wildcard wad/*.v wad/*.h) $(SOURCES)
WAD_INCLUDES = -I"$(abspath $(ANSI_DIR)/upstream/src)"
WAD_LINK = $(foreach object,$(WAD_OBJECTS),"$(abspath $(object))")
WAD := $(BUILD)/doom1.wad
IWAD ?= $(WAD)
WAD_SHA256 := 1d7d43be501e67d927e415e0b8f3e29c3bf33075e859721816f652a526cac771

.DEFAULT_GOAL := all
.DELETE_ON_ERROR:
.PHONY: all run bench snapshot check check-wad run-wad run-wad-window wad-snapshot wad-bench wad-bench-edges vtk-doom doom-vtk doom-cfabric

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
	cd "$(ROOT)" && $(V) test "$(EXAMPLE)/game_test.v"

check-wad: $(WAD_OBJECTS) $(WAD) $(TERMINAL_SOURCES)
	cd "$(ROOT)" && $(V) $(WAD_VFLAGS) -enable-globals \
		-cflags '$(WAD_INCLUDES)' -ldflags '$(WAD_LINK)' \
		"$(EXAMPLE)/wad/controls_test.v"

$(WAD): | $(BUILD)
	curl -fLsS --retry 2 -o "$@.tmp" "https://raw.githubusercontent.com/GroundUpCoder/ansi-doom/$(ANSI_REV)/doom1.wad"
	printf '%s  %s\n' "$(WAD_SHA256)" "$@.tmp" | shasum -a 256 -c -
	mv "$@.tmp" "$@"

$(BUILD)/$(ANSI_ROOT).tar.gz: | $(BUILD)
	curl -fLsS --retry 2 -o "$@.tmp" "https://codeload.github.com/GroundUpCoder/ansi-doom/tar.gz/$(ANSI_REV)"
	mv "$@.tmp" "$@"

$(ANSI_DIR)/.extracted: $(BUILD)/$(ANSI_ROOT).tar.gz
	tar -xzf "$<" -C "$(BUILD)" "$(ANSI_ROOT)/doom.c" "$(ANSI_ROOT)/LICENSE" \
		"$(ANSI_ROOT)/README.md" "$(ANSI_ROOT)/upstream/src"
	touch "$@"

$(BUILD)/ansi-doom.o: wad/engine.c $(ANSI_DIR)/.extracted Makefile
	$(CC) -std=c99 -O2 $(CFLAGS) -Dmain=ansi_doom_main -I"$(ANSI_DIR)" -c "$<" -o "$@"

$(WAD_STATE): wad/state.c wad/host.h $(ANSI_DIR)/.extracted Makefile
	$(CC) -std=c99 -O2 $(CFLAGS) $(WAD_CFLAGS) -I"$(ANSI_DIR)/upstream/src" -c "$<" -o "$@"

$(WAD_APP)-step: EDGE_FLAGS := -d v3d_step_edges
$(WAD_APP)-fixed: EDGE_FLAGS := -d v3d_fixed_edges
$(WAD_APPS): $(WAD_OBJECTS) $(WAD_SOURCES) $(WINDOW_SOURCES) $(TERMINAL_SOURCES)
	cd "$(ROOT)" && $(V) $(VFLAGS) $(WAD_VFLAGS) $(EDGE_FLAGS) -enable-globals \
		-cflags '$(WAD_INCLUDES)' -ldflags '$(WAD_LINK)' \
		-o "$(EXAMPLE)/$@" "$(EXAMPLE)/wad"

vtk-doom: $(VTK_APP).vtk-app
ifeq ($(IWAD),$(WAD))
vtk-doom: $(VTK_WAD)
endif

$(VTK_APP): $(WAD_OBJECTS) $(WAD_SOURCES) $(VIT_SOURCES) $(wildcard $(ROOT)/app/vtkcolor/*.v) \
		$(ROOT)/app/vtk.mk $(VTK_SHARED_INPUTS) | shared-toolkit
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

run-wad: $(WAD_RUN) $(IWAD)
	cd "$(BUILD)" && ./$(notdir $<) -iwad "$(abspath $(IWAD))" $(WAD_START) $(WAD_ARGS)

run-wad-window: $(WAD_RUN) $(IWAD)
	cd "$(BUILD)" && ./$(notdir $<) --window -iwad "$(abspath $(IWAD))" $(WAD_START) $(WAD_ARGS)

wad-snapshot: $(WAD_RUN) $(IWAD)
	cd "$(BUILD)" && ./$(notdir $<) --snapshot "$(abspath $(WAD_SNAPSHOT))" \
		-iwad "$(abspath $(IWAD))" -warp 1 1 $(WAD_ARGS)

wad-bench: $(WAD_RUN) $(IWAD)
wad-bench-edges: $(WAD_APPS) $(IWAD)
wad-bench wad-bench-edges:
	@set -e; cd "$(BUILD)"; for app in $(notdir $(filter $(WAD_APPS),$^)); do \
		echo "$$app"; "./$$app" --bench "$(FRAMES)" \
			-iwad "$(abspath $(IWAD))" -warp 1 1 -nomonsters -config bench.cfg $(WAD_ARGS); \
	done

# CFabric builds the Vit console frontend directly and links the engine
# objects with the host linker. --grow-buffers lifts its 1 MiB static source
# buffer, which vlib's generated modules exceed.
CFABRIC_FLAGS ?= --grow-buffers
CFABRIC_APP := $(BUILD)/cfabric-doom$(WAD_SUFFIX)

CFABRIC_WAD := $(filter-out wad/entry_% wad/window_% wad/vtk_% %_test.v,$(wildcard wad/*.v))
CFABRIC_SOURCES := $(CFABRIC_WAD) $(wildcard wad/*.h cfabric/* $(ROOT)/lib/v3d/*.v) $(TERMINAL_SOURCES)

$(CFABRIC_APP): $(WAD_OBJECTS) $(CFABRIC_SOURCES) Makefile
	@set -e; \
		stage=$$(mktemp -d "$(abspath $(BUILD))/cfabric.XXXXXX"); \
		trap 'rm -rf "$$stage"' 0; \
		V="$(V)" sh cfabric/stage.sh "$$stage" "$(abspath $(VIT_DIR))" $(CFABRIC_WAD); \
		$(CFABRIC) $(CFABRIC_FLAGS) $(if $(WAD_SUFFIX),-D v3d_doom_no_jump) --exe -o "$@" \
			$(WAD_INCLUDES) $(WAD_OBJECTS) "$$stage/wad/main.c.v"

doom-cfabric: $(CFABRIC_APP) $(IWAD)
	cd "$(BUILD)" && ./$(notdir $<) -iwad "$(abspath $(IWAD))" $(WAD_START) $(WAD_ARGS)
