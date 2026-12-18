V ?= v
VFLAGS ?= -prod
CFABRIC ?= cfabric
CFABRIC_FLAGS ?=
VTK_DIR ?= $(if $(wildcard vtk/v.mod),vtk,../../../vtk)
TARGET = ../../build/standalone/vtk-tender$(VTK_EXE_EXT)
CFABRIC_TARGET = ../../build/standalone/vtk-tender-cfabric$(VTK_EXE_EXT)
SHARED_TARGET = ../../build/vtk-tender$(VTK_EXE_EXT)
VIT_DIR ?= $(firstword $(wildcard ../../vit ../../../vit $(HOME)/.vmodules/vit) ../../../vit)
MODULES = $(abspath $(VTK_DIR)/..)|@vlib|@vmodules
SHARED_MODULES = $(CURDIR)/shared|@vlib|@vmodules
SOURCES = $(wildcard *.v ../vtkcolor/*.v ../../lib/v3d/*.v $(VIT_DIR)/*.v $(VIT_DIR)/v.mod) ../../v3d/alias.v ../../v.mod Makefile
SHARED_SOURCES = $(SOURCES) $(wildcard shared/vtkshared/*.v) ../vtk.mk
VTK_SOURCES = $(wildcard $(VTK_DIR)/lib/*.v $(VTK_DIR)/lib/*.h $(VTK_DIR)/render/*.v) $(VTK_DIR)/v.mod

.DEFAULT_GOAL := all
include ../vtk.mk

.PHONY: all run check cfabric toolkit shared run-shared plugin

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

cfabric: $(CFABRIC_TARGET)

# Stage the projects under one module root for CFabric's import lookup.
$(CFABRIC_TARGET): $(SOURCES) $(VTK_SOURCES) | toolkit
	@mkdir -p "$(@D)"
	@set -e; \
		stage=$$(mktemp -d "$(abspath $(@D))/vtk-tender-cfabric.XXXXXX"); \
		trap 'rm -rf "$$stage"' 0; \
		mkdir -p "$$stage/app/vtk-tender" "$$stage/lib"; \
		ln -s "$(abspath ../../v.mod)" "$$stage/v.mod"; \
		ln -s "$(abspath $(VIT_DIR))" "$$stage/vit"; \
		ln -s "$(abspath ../../v3d)" "$$stage/v3d"; \
		ln -s "$(abspath ../../lib/v3d)" "$$stage/lib/v3d"; \
		ln -s "$(abspath ../vtkcolor)" "$$stage/app/vtkcolor"; \
		ln -s "$(abspath $(VTK_DIR))/lib/"* "$$stage/lib/"; \
		ln -s "$(abspath $(VTK_DIR))/render" "$(abspath $(VTK_DIR))/v.mod" "$$stage/lib/"; \
		ln -s lib "$$stage/vtk"; \
		cp $(filter-out %_test.v,$(wildcard *.v)) "$$stage/app/vtk-tender/"; \
		$(CFABRIC) $(CFABRIC_FLAGS) --exe -o "$$stage/$(@F)" "$$stage/app/vtk-tender"; \
		mv "$$stage/$(@F)" "$@"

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
