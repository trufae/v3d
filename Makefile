V ?= v
VFLAGS ?= -prod
VUI_FLAGS ?= $(filter-out -prod,$(VFLAGS))
BACKEND ?= image
MODULE_PATH = -path '$(CURDIR)/lib|@vlib|@vmodules'
SOURCES = $(wildcard lib/v3d/*.v examples/demo/*.v) v.mod Makefile
RENDER_SOURCES = $(SOURCES) $(wildcard examples/render/*.v)

.PHONY: all check native ppm render

all: build/native build/demo.ppm

build/native: $(SOURCES) $(wildcard examples/native/*.v lib/v3d/ggframe/*.v)
	@mkdir -p build
	$(V) $(VFLAGS) $(MODULE_PATH) -o $@ examples/native

build/image build/ppm: $(RENDER_SOURCES) $(wildcard lib/v3d/image/*.v)
	@mkdir -p build
	$(V) $(VFLAGS) $(MODULE_PATH) -o $@ examples/render

build/stiv: $(wildcard lib/v3d/stiv/*.v)
build/sdl: $(wildcard lib/v3d/sdl/*.v)
build/vui: $(RENDER_SOURCES) $(wildcard lib/v3d/vui/*.v lib/v3d/ggframe/*.v)
	@mkdir -p build
	$(V) $(VUI_FLAGS) $(MODULE_PATH) -d v3d_vui -o $@ examples/render

build/stiv build/sdl: $(RENDER_SOURCES)
	@mkdir -p build
	$(V) $(VFLAGS) $(MODULE_PATH) -d v3d_$(@F) -o $@ examples/render

render: build/$(BACKEND)

check:
	$(V) $(MODULE_PATH) test tests examples/native lib/v3d/image lib/v3d/stiv

native: build/native
	./build/native

build/demo.ppm: build/ppm
	./build/ppm $@

ppm: build/demo.ppm
