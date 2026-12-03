V ?= v
VFLAGS ?= -prod
VTK_DIR ?= $(if $(wildcard vtk/v.mod),vtk,../../../vtk)
VTK_INCLUDE_DIR ?= $(if $(wildcard $(R2PM_PREFIX)/include/vtk.h),$(R2PM_PREFIX)/include,$(VTK_DIR)/include)
VTK_LIB_DIR ?= $(if $(R2PM_PREFIX),$(R2PM_PREFIX)/lib,$(VTK_DIR)/build/shared)

TARGET = ../../build/vtk3d
SHARED_TARGET = ../../build/vtk3d-shared
PLUGIN_TARGET = ../../build/vtk3d-plugin
MODULES = $(abspath $(VTK_DIR)/..)|@vlib
SHARED_MODULES = $(CURDIR)/shared|@vlib
SOURCES = $(wildcard *.v ../../lib/v3d/*.v ../../lib/v3d/stiv/*.v) ../../v3d/alias.v ../../v.mod Makefile
VTK_SOURCES = $(wildcard $(VTK_DIR)/lib/*.v $(VTK_DIR)/lib/*.h $(VTK_DIR)/render/*.v) $(VTK_DIR)/v.mod

VTK_LINK = -L"$(abspath $(VTK_LIB_DIR))" -lvtk
ifeq ($(OS),Windows_NT)
ifeq ($(origin CC),default)
CC = gcc
endif
SHARED_TARGET := $(SHARED_TARGET).exe
PLUGIN_TARGET := $(PLUGIN_TARGET).dll
VTK_LIBRARY = $(VTK_LIB_DIR)/vtk.dll
VTK_IMPLIB = $(VTK_LIB_DIR)/libvtk.dll.a
VTK_RUN_ENV = PATH="$(abspath $(VTK_LIB_DIR)):$$PATH"
else ifeq ($(shell uname -s),Darwin)
PLUGIN_TARGET := $(PLUGIN_TARGET).dylib
VTK_LIBRARY = $(VTK_LIB_DIR)/libvtk.dylib
VTK_LINK += -Wl,-rpath,"$(abspath $(VTK_LIB_DIR))"
VTK_RUN_ENV = DYLD_LIBRARY_PATH="$(abspath $(VTK_LIB_DIR))$${DYLD_LIBRARY_PATH:+:$$DYLD_LIBRARY_PATH}"
else
PLUGIN_TARGET := $(PLUGIN_TARGET).so
VTK_LIBRARY = $(VTK_LIB_DIR)/libvtk.so
VTK_LINK += -Wl,-rpath,"$(abspath $(VTK_LIB_DIR))"
VTK_RUN_ENV = LD_LIBRARY_PATH="$(abspath $(VTK_LIB_DIR))$${LD_LIBRARY_PATH:+:$$LD_LIBRARY_PATH}"
endif

.PHONY: all run check toolkit shared run-shared shared-toolkit plugin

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

shared-toolkit:
	@test -f "$(VTK_INCLUDE_DIR)/vtk.h" || { echo 'Set VTK_INCLUDE_DIR to the directory containing vtk.h.' >&2; exit 1; }
	@test -f "$(VTK_LIBRARY)" || { echo "Missing $(VTK_LIBRARY). Run make shared in VTK or set VTK_LIB_DIR." >&2; exit 1; }
ifeq ($(OS),Windows_NT)
	@test -f "$(VTK_IMPLIB)" || { echo "Missing $(VTK_IMPLIB). Run make shared in VTK or set VTK_LIB_DIR." >&2; exit 1; }
endif

shared: shared-toolkit
	@mkdir -p "$(dir $(SHARED_TARGET))"
	$(V) $(VFLAGS) -cc "$(CC)" -d vtk3d_shared -path '$(SHARED_MODULES)' \
		-cflags '-I"$(abspath $(VTK_INCLUDE_DIR))"' -ldflags '$(VTK_LINK)' -o "$(SHARED_TARGET)" .

run-shared: shared
	$(VTK_RUN_ENV) "$(SHARED_TARGET)" $(ARGS)

plugin: shared-toolkit
	@mkdir -p "$(dir $(PLUGIN_TARGET))"
	$(V) $(VFLAGS) -cc "$(CC)" -shared -d vtk3d_shared -d vtk3d_plugin -path '$(SHARED_MODULES)' \
		-cflags '-I"$(abspath $(VTK_INCLUDE_DIR))"' -ldflags '$(VTK_LINK)' -o "$(PLUGIN_TARGET)" .
