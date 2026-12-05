V ?= v
VFLAGS ?= -prod
VTK_DIR ?= $(if $(wildcard vtk/v.mod),vtk,../../../vtk)
TARGET = ../../build/standalone/vtk-tender$(VTK_EXE_EXT)
SHARED_TARGET = ../../build/vtk-tender$(VTK_EXE_EXT)
MODULES = $(abspath $(VTK_DIR)/..)|@vlib
SHARED_MODULES = $(CURDIR)/shared|@vlib
SOURCES = $(wildcard *.v ../vtkcolor/*.v ../../lib/v3d/*.v ../../lib/v3d/stiv/*.v) ../../v3d/alias.v ../../v.mod Makefile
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
	$(V) $(VFLAGS) -cc "$(CC)" -d vtk_tender_shared -path '$(SHARED_MODULES)' \
		-cflags '$(VTK_CFLAGS)' -ldflags '$(VTK_LINK)' -o "$@" .

run-shared: shared
	$(VTK_RUN_ENV) "$(SHARED_TARGET)" $(ARGS)

plugin: $(SHARED_TARGET).vtk-app $(SHARED_TARGET)$(VTK_PLUGIN_SUFFIX)

$(SHARED_TARGET)$(VTK_PLUGIN_SUFFIX): $(SHARED_SOURCES) $(VTK_SHARED_INPUTS) | shared-toolkit
	@mkdir -p "$(@D)"
	$(V) $(VFLAGS) -cc "$(CC)" -shared -d vtk_tender_shared -d vtk_tender_plugin -path '$(SHARED_MODULES)' \
		-cflags '$(VTK_CFLAGS)' -ldflags '$(VTK_LINK)' -o "$@" .
