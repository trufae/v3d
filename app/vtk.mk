VTK_INCLUDE_DIR ?= $(if $(wildcard $(R2PM_PREFIX)/include/vtk.h),$(R2PM_PREFIX)/include,$(VTK_DIR)/include)
VTK_LIB_DIR ?= $(if $(R2PM_PREFIX),$(R2PM_PREFIX)/lib,$(VTK_DIR)/build$(if $(wildcard $(VTK_DIR)/build/shared/$(VTK_LIB_NAME)),/shared))
VTK_CFLAGS = -I"$(abspath $(VTK_INCLUDE_DIR))"
VTK_LINK = -L"$(abspath $(VTK_LIB_DIR))" -lvtk

ifeq ($(OS),Windows_NT)
ifeq ($(origin CC),default)
CC = gcc
endif
VTK_EXE_EXT = .exe
VTK_LIB_EXT = .dll
VTK_LIB_NAME = vtk.dll
VTK_IMPLIB = $(VTK_LIB_DIR)/libvtk.dll.a
VTK_RUN_ENV = PATH="$(abspath $(VTK_LIB_DIR)):$$PATH"
else ifeq ($(shell uname -s),Darwin)
VTK_LIB_EXT = .dylib
VTK_LIB_NAME = libvtk.dylib
VTK_LINK += -Wl,-rpath,"$(abspath $(VTK_LIB_DIR))"
else
VTK_LIB_EXT = .so
VTK_LIB_NAME = libvtk.so
VTK_LINK += -Wl,-rpath,"$(abspath $(VTK_LIB_DIR))"
endif

VTK_LIBRARY = $(VTK_LIB_DIR)/$(VTK_LIB_NAME)
VTK_PLUGIN_SUFFIX = .vtk-plugin$(VTK_LIB_EXT)
VTK_SHARED_INPUTS = $(wildcard $(VTK_INCLUDE_DIR)/vtk.h $(VTK_LIBRARY) $(VTK_IMPLIB))

%.vtk-app: %
	$(VTK_RUN_ENV) "$(abspath $<)" --app-info > "$@.tmp"
	mv "$@.tmp" "$@"

.PHONY: shared-toolkit
shared-toolkit:
	@test -f "$(VTK_INCLUDE_DIR)/vtk.h" || { echo 'Set VTK_INCLUDE_DIR to the directory containing vtk.h.' >&2; exit 1; }
	@test -f "$(VTK_LIBRARY)" || { echo "Missing $(VTK_LIBRARY). Run make lib in VTK or set VTK_LIB_DIR." >&2; exit 1; }
ifeq ($(OS),Windows_NT)
	@test -f "$(VTK_IMPLIB)" || { echo "Missing $(VTK_IMPLIB). Run make lib in VTK or set VTK_LIB_DIR." >&2; exit 1; }
endif
