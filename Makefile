V ?= v
VFLAGS ?= -prod
VUI_FLAGS ?= $(filter-out -prod,$(VFLAGS))
BACKEND ?= image
SOURCES = $(wildcard lib/v3d/*.v examples/demo/*.v) v3d/alias.v v.mod Makefile
RENDER_SOURCES = $(SOURCES) $(wildcard examples/render/*.v)
STIV_SOURCES = $(wildcard lib/v3d/stiv/*.v examples/termkeys/*.v examples/stivsettings/*.v)
FLIGHT_SOURCES = $(wildcard lib/v3d/*.v examples/flight/*.v) $(STIV_SOURCES) v3d/alias.v v.mod Makefile
FLIGHT_SDL_SOURCES = $(FLIGHT_SOURCES) $(wildcard lib/v3d/sdl/*.v)

.PHONY: all check flight flight-sdl flight-vui native ppm render

all: build/native build/demo.ppm

build/native: $(SOURCES) $(wildcard examples/native/*.v lib/v3d/ggframe/*.v)
	@mkdir -p build
	$(V) $(VFLAGS) -o $@ examples/native

build/image build/ppm: $(RENDER_SOURCES) $(wildcard lib/v3d/image/*.v)
	@mkdir -p build
	$(V) $(VFLAGS) -o $@ examples/render

build/stiv: $(STIV_SOURCES)
build/sdl: $(wildcard lib/v3d/sdl/*.v)
build/vui: $(RENDER_SOURCES) $(wildcard lib/v3d/vui/*.v lib/v3d/ggframe/*.v)
	@mkdir -p build
	$(V) $(VUI_FLAGS) -d v3d_vui -o $@ examples/render

build/stiv build/sdl: $(RENDER_SOURCES)
	@mkdir -p build
	$(V) $(VFLAGS) -d v3d_$(@F) -o $@ examples/render

clean:
	rm -rf build

render: build/$(BACKEND)

check:
	$(V) test tests examples/flight examples/native lib/v3d/image lib/v3d/stiv

native: build/native
	./build/native

flight: build/flight
	./build/flight

build/flight: $(FLIGHT_SOURCES)
	@mkdir -p build
	$(V) $(VFLAGS) -o $@ examples/flight

flight-sdl: build/flight-sdl
	./build/flight-sdl

build/flight-sdl: $(FLIGHT_SDL_SOURCES)
	@mkdir -p build
	$(V) $(VFLAGS) -d v3d_sdl -o $@ examples/flight

flight-vui: build/flight-vui
	./build/flight-vui

build/flight-vui: $(FLIGHT_SOURCES) $(wildcard lib/v3d/vui/*.v lib/v3d/ggframe/*.v)
	@mkdir -p build
	$(V) $(VUI_FLAGS) -d v3d_vui -o $@ examples/flight

build/demo.ppm: build/ppm
	./build/ppm $@

ppm: build/demo.ppm
