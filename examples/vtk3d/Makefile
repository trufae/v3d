V ?= v
VFLAGS ?= -prod

TARGET = ../../build/vtk3d
MODULES = $(CURDIR)|@vlib
SOURCES = $(wildcard *.v ../../lib/v3d/*.v ../../lib/v3d/stiv/*.v vtk/lib/*.v vtk/render/*.v) \
	$(wildcard vtk/lib/*.h vtk/render/*.h) ../../v3d/alias.v ../../v.mod vtk/v.mod Makefile

.PHONY: all run check toolkit

all: $(TARGET)

toolkit:
	@test -f vtk/v.mod || { echo 'Place the VTK checkout alongside v3d so that examples/vtk3d/vtk resolves to it.' >&2; exit 1; }

$(TARGET): $(SOURCES) | toolkit
	@mkdir -p $(@D)
	$(V) $(VFLAGS) -path '$(MODULES)' -o $@ .

run: $(TARGET)
	$(TARGET) $(ARGS)

check: toolkit
	$(V) -path '$(MODULES)' test .
