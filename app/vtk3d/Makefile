V ?= v
VFLAGS ?= -prod
VTK_DIR ?= $(if $(wildcard vtk/v.mod),vtk,../../../vtk)
TARGET = ../../build/vtk3d$(VTK_EXE_EXT)
SHARED_TARGET = ../../build/vtk3d-shared$(VTK_EXE_EXT)
PLUGIN_TARGET = ../../build/vtk3d-plugin$(VTK_LIB_EXT)
DESKTOP_TARGET = ../../build/vtk-3d$(VTK_EXE_EXT)
MODULES = $(abspath $(VTK_DIR)/..)|@vlib
SHARED_MODULES = $(CURDIR)/shared|@vlib
SOURCES = $(wildcard *.v ../../lib/v3d/*.v ../../lib/v3d/stiv/*.v) ../../v3d/alias.v ../../v.mod Makefile
SHARED_SOURCES = $(SOURCES) $(wildcard shared/vtkshared/*.v) ../vtk.mk
VTK_SOURCES = $(wildcard $(VTK_DIR)/lib/*.v $(VTK_DIR)/lib/*.h $(VTK_DIR)/render/*.v) $(VTK_DIR)/v.mod

.DEFAULT_GOAL := all
include ../vtk.mk

.PHONY: all run check toolkit shared run-shared plugin

all: $(TARGET)

toolkit:
	@test -f "$(VTK_DIR)/v.mod" || { echo 'Set VTK_DIR to the VTK checkout.' >&2; exit 1; }

$(TARGET): $(SOURCES) $(VTK_SOURCES) | toolkit
	@mkdir -p $(@D)
	$(V) $(VFLAGS) -path '$(MODULES)' -o $@ .

run: $(TARGET)
	$(TARGET) $(ARGS)

check: toolkit
	$(V) -path '$(MODULES)' test .

shared: $(SHARED_TARGET)

$(SHARED_TARGET): $(SHARED_SOURCES) $(VTK_SHARED_INPUTS) | shared-toolkit
	@mkdir -p "$(@D)"
	$(V) $(VFLAGS) -cc "$(CC)" -d vtk3d_shared -path '$(SHARED_MODULES)' \
		-cflags '$(VTK_CFLAGS)' -ldflags '$(VTK_LINK)' -o "$@" .

run-shared: shared
	$(VTK_RUN_ENV) "$(SHARED_TARGET)" $(ARGS)

plugin: $(DESKTOP_TARGET).vtk-app $(DESKTOP_TARGET)$(VTK_PLUGIN_SUFFIX)

$(PLUGIN_TARGET): $(SHARED_SOURCES) $(VTK_SHARED_INPUTS) | shared-toolkit
	@mkdir -p "$(@D)"
	$(V) $(VFLAGS) -cc "$(CC)" -shared -d vtk3d_shared -d vtk3d_plugin -path '$(SHARED_MODULES)' \
		-cflags '$(VTK_CFLAGS)' -ldflags '$(VTK_LINK)' -o "$@" .

$(DESKTOP_TARGET): $(SHARED_TARGET)
	cp "$<" "$@"

$(DESKTOP_TARGET).vtk-app: $(DESKTOP_TARGET)
	$(VTK_RUN_ENV) "$(abspath $<)" --app-info > "$@.tmp"
	mv "$@.tmp" "$@"

$(DESKTOP_TARGET)$(VTK_PLUGIN_SUFFIX): $(PLUGIN_TARGET)
	cp "$<" "$@"
