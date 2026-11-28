V ?= v
VFLAGS ?= -prod
VUI_FLAGS ?= $(filter-out -prod,$(VFLAGS))
BACKEND ?= image
ARM64_CC ?= aarch64-linux-gnu-gcc
ARM64_PKG_CFG ?= aarch64-linux-gnu-pkg-config
SYSROOT ?=
SOURCES = $(wildcard lib/v3d/*.v examples/demo/*.v) v3d/alias.v v.mod Makefile
RENDER_SOURCES = $(SOURCES) $(wildcard examples/render/*.v)
STIV_SOURCES = $(wildcard lib/v3d/stiv/*.v examples/termkeys/*.v examples/stivsettings/*.v)
FLIGHT_SOURCES = $(wildcard lib/v3d/*.v examples/flight/*.v) $(STIV_SOURCES) v3d/alias.v v.mod Makefile
FLIGHT_SDL_SOURCES = $(FLIGHT_SOURCES) $(wildcard lib/v3d/sdl/*.v)

ifneq ($(strip $(SYSROOT)),)
ARM64_SYSFLAGS = --sysroot="$(SYSROOT)"
ARM64_SDL_DIRS = $(SYSROOT)/usr/lib/aarch64-linux-gnu $(SYSROOT)/usr/lib
ARM64_SDL_LIB = $(firstword $(wildcard $(addsuffix /libSDL2.so,$(ARM64_SDL_DIRS))) \
	$(wildcard $(addsuffix /libSDL2-2.0.so.0,$(ARM64_SDL_DIRS))))
ARM64_SDL_CFLAGS ?= -I"$(SYSROOT)/usr/include/SDL2"
ARM64_SDL_LIBS ?= $(if $(ARM64_SDL_LIB),"$(ARM64_SDL_LIB)",-lSDL2)
else
ARM64_SDL_CFLAGS ?= $(shell $(ARM64_PKG_CFG) --cflags sdl2)
ARM64_SDL_LIBS ?= $(shell $(ARM64_PKG_CFG) --libs sdl2)
endif

.PHONY: all check flight flight-sdl flight-sdl-arm64 flight-vui native ppm render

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

flight-sdl-arm64:
	@mkdir -p build
	@printf '%s\n' '#!/bin/sh' 'exec $(ARM64_CC) "$$@"' > build/flight-sdl-aarch64-cc
	@chmod +x build/flight-sdl-aarch64-cc
	$(V) $(VFLAGS) -os linux -arch arm64 -d v3d_sdl -d v3d_sdl_explicit \
		-cc "$(CURDIR)/build/flight-sdl-aarch64-cc" \
		-cflags '$(ARM64_SYSFLAGS) $(ARM64_SDL_CFLAGS)' -ldflags '$(ARM64_SDL_LIBS)' \
		-o build/flight-sdl-aarch64 examples/flight

flight-vui: build/flight-vui
	./build/flight-vui

build/flight-vui: $(FLIGHT_SOURCES) $(wildcard lib/v3d/vui/*.v lib/v3d/ggframe/*.v)
	@mkdir -p build
	$(V) $(VUI_FLAGS) -d v3d_vui -o $@ examples/flight

build/demo.ppm: build/ppm
	./build/ppm $@

ppm: build/demo.ppm
