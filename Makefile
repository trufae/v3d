V ?= v
.DEFAULT_GOAL := all
ROOT := .
include app/vit.mk
VFLAGS ?= -prod
VUI_FLAGS ?= $(filter-out -prod,$(VFLAGS))
BACKEND ?= image
EMCC ?= emcc
WEB_LIBGC ?= $(shell $(V) env VROOT)/thirdparty/libgc
WEB_DIR = examples/flight/web
WEB_BUILD = build/flight-web
ARM64_CC ?= aarch64-linux-gnu-gcc
ARM64_PKG_CFG ?= aarch64-linux-gnu-pkg-config
SYSROOT ?=
VTK_DIR ?= $(if $(wildcard vtk/v.mod),vtk,../vtk)
SOURCES = $(wildcard lib/v3d/*.v examples/demo/*.v) v3d/alias.v v.mod Makefile
RENDER_SOURCES = $(SOURCES) $(wildcard examples/render/*.v)
STIV_SOURCES = $(VIT_SOURCES) $(wildcard lib/v3d/stiv/*.v examples/termkeys/*.v examples/stivsettings/*.v)
PLAYBACK_SOURCES = $(wildcard lib/v3d/*.v lib/v3d/image/*.v examples/playback/*.v) $(STIV_SOURCES) v3d/alias.v image/alias.v stiv/alias.v v.mod Makefile
FLIGHT_SOURCES = $(wildcard lib/v3d/*.v examples/flight/*.v) $(STIV_SOURCES) v3d/alias.v v.mod Makefile
FLIGHT_SDL_SOURCES = $(FLIGHT_SOURCES) $(wildcard lib/v3d/sdl/*.v)
VTK_FLIGHT_SOURCES = $(FLIGHT_SOURCES) $(wildcard app/vtkcolor/*.v)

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

.PHONY: all check doom-vtk flight flight-sdl flight-sdl-arm64 flight-vtk flight-vui flight-web native ppm render vtk-apps vtk-doom vtk-flight vtk-tender

all: lib build/demo.ppm

include app/vtk.mk
include bindings/c/shared.mk

# Exercise the installed headers and libraries together without touching the system.
.PHONY: test-stack
SDK := $(abspath $(BUILD_DIR)/sdk)
STACK_LIBS = $$(PKG_CONFIG_PATH="$(SDK)/lib/pkgconfig" pkg-config --cflags --libs vtk vit v3d)
test-stack: $(VIT_SOURCES)
	$(MAKE) -C "$(VIT_DIR)" install-lib DESTDIR= PREFIX="$(SDK)"
	$(MAKE) -C "$(VTK_DIR)" install-lib DESTDIR= PREFIX="$(SDK)" VIT_DIR="$(abspath $(VIT_DIR))"
	$(MAKE) install-lib DESTDIR= PREFIX="$(SDK)"
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c99 tests/shared/stack.c $(LDFLAGS) \
		$(STACK_LIBS) $(LDLIBS) -o "$(SDK)/stack$(VTK_EXE_EXT)"
	PATH="$(SDK)/bin:$$PATH" "$(SDK)/stack$(VTK_EXE_EXT)"
ifeq ($(V3D_OS),Linux)
	# Load the other libraries after V3D initializes its worker signals.
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c99 -pthread tests/shared/threads.c $(LDFLAGS) \
		-Wl,--no-as-needed $(STACK_LIBS) $(LDLIBS) -o "$(SDK)/threads"
	timeout -s KILL 30 "$(SDK)/threads"
endif

VTK_FLIGHT = build/vtk-flight$(VTK_EXE_EXT)
VTK_FLIGHT_FLAGS = -cc "$(CC)" -enable-globals -d v3d_vtk -cflags '$(VTK_CFLAGS)' -ldflags '$(VTK_LINK)'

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

BENCH_FRAMES ?= 30
BENCH_WORKERS ?= 1
.PHONY: bench bench-edges
bench: build/v3d-bench
	./build/v3d-bench $(BENCH_FRAMES) $(BENCH_WORKERS)

BENCH_APPS := build/v3d-bench build/v3d-bench-step build/v3d-bench-fixed
bench-edges: $(BENCH_APPS)
	@set -e; for app in $(BENCH_APPS); do \
		echo "$$app"; "./$$app" $(BENCH_FRAMES) $(BENCH_WORKERS); \
	done

build/v3d-bench-step: EDGE_FLAGS := -d v3d_step_edges
build/v3d-bench-fixed: EDGE_FLAGS := -d v3d_fixed_edges
$(BENCH_APPS): $(wildcard lib/v3d/*.v examples/benchmark/*.v) v3d/alias.v v.mod Makefile
	@mkdir -p build
	$(V) $(VFLAGS) $(EDGE_FLAGS) -o $@ examples/benchmark

check: $(VIT_SOURCES)
	$(V) -d v3d_stiv -check examples/render
	$(V) test tests lib/v3d/*_test.v examples/benchmark examples/flight examples/native examples/playback examples/r2ai examples/render lib/v3d/font lib/v3d/image

native: build/native
	./build/native

flight: build/flight
	./build/flight

build/flight: $(FLIGHT_SOURCES)
	@mkdir -p build
	$(V) $(VFLAGS) -o $@ examples/flight

flight-vtk: vtk-flight
	$(VTK_RUN_ENV) ./$(VTK_FLIGHT) $(ARGS)

vtk-flight: $(VTK_FLIGHT).vtk-app $(VTK_FLIGHT)$(VTK_PLUGIN_SUFFIX)

$(VTK_FLIGHT): $(VTK_FLIGHT_SOURCES) app/vtk.mk $(VTK_SHARED_INPUTS) | shared-toolkit
	@mkdir -p $(@D)
	$(V) $(VFLAGS) $(VTK_FLIGHT_FLAGS) -o "$@" examples/flight

$(VTK_FLIGHT)$(VTK_PLUGIN_SUFFIX): $(VTK_FLIGHT_SOURCES) app/vtk.mk $(VTK_SHARED_INPUTS) | shared-toolkit
	@mkdir -p $(@D)
	$(V) $(VFLAGS) $(VTK_FLIGHT_FLAGS) -shared -d v3d_vtk_plugin -o "$@" examples/flight

vtk-tender:
	$(MAKE) -C app/vtk-tender plugin VTK_DIR="$(abspath $(VTK_DIR))" VIT_DIR="$(abspath $(VIT_DIR))" \
		VTK_LIB_DIR="$(abspath $(VTK_LIB_DIR))" VTK_INCLUDE_DIR="$(abspath $(VTK_INCLUDE_DIR))"

doom-vtk: vtk-doom

vtk-doom doom-vtk:
	$(MAKE) -C examples/doom $@ VTK_DIR="$(abspath $(VTK_DIR))" VIT_DIR="$(abspath $(VIT_DIR))" \
		VTK_LIB_DIR="$(abspath $(VTK_LIB_DIR))" VTK_INCLUDE_DIR="$(abspath $(VTK_INCLUDE_DIR))"

vtk-apps: vtk-doom vtk-flight vtk-tender

flight-sdl: build/flight-sdl
	./build/flight-sdl

build/flight-sdl: $(FLIGHT_SDL_SOURCES)
	@mkdir -p build
	$(V) $(VFLAGS) -d v3d_sdl -o $@ examples/flight

flight-sdl-arm64:
	@mkdir -p build
	@printf '%s\n' '#!/bin/sh' 'exec $(ARM64_CC) "$$@"' > build/flight-sdl-aarch64-cc
	@chmod +x build/flight-sdl-aarch64-cc
	$(V) $(VFLAGS) -os linux -arch arm64 -d v3d_sdl -d v3d_sdl_explicit -d v3d_handheld \
		-cc "$(CURDIR)/build/flight-sdl-aarch64-cc" \
		-cflags '$(ARM64_SYSFLAGS) $(ARM64_SDL_CFLAGS)' -ldflags '$(ARM64_SDL_LIBS)' \
		-o build/flight-sdl-aarch64 examples/flight

flight-vui: build/flight-vui
	./build/flight-vui

build/flight-vui: $(FLIGHT_SOURCES) $(wildcard lib/v3d/vui/*.v lib/v3d/ggframe/*.v)
	@mkdir -p build
	$(V) $(VUI_FLAGS) -d v3d_vui -o $@ examples/flight

flight-web:
	@mkdir -p $(WEB_BUILD)
	$(V) $(VFLAGS) -os wasm32_emscripten -cc "$(EMCC)" -gc none -enable-globals \
		-d v3d_web -d no_segfault_handler -o $(WEB_BUILD)/generated.c examples/flight
	# The V C preamble can include ptrace.h, which the Emscripten SDK lacks.
	sed '/^#include <sys\/ptrace.h>$$/d' $(WEB_BUILD)/generated.c > $(WEB_BUILD)/game.c
	$(EMCC) -O2 -I"$(WEB_LIBGC)/include" -include examples/flight/web_heap.h \
		-c $(WEB_BUILD)/game.c -o $(WEB_BUILD)/game.o
	$(EMCC) -O2 -I"$(WEB_LIBGC)/include" -c examples/flight/web_heap.c -o $(WEB_BUILD)/heap.o
	# Emscripten 3.1.67's clang crashes when optimizing the bundled collector.
	$(EMCC) -O0 -I"$(WEB_LIBGC)/include" -DALL_INTERIOR_POINTERS=1 -DGC_BUILTIN_ATOMIC=1 \
		-c "$(WEB_LIBGC)/gc.c" -o $(WEB_BUILD)/gc.o
	$(EMCC) -O2 $(WEB_BUILD)/game.o $(WEB_BUILD)/heap.o $(WEB_BUILD)/gc.o \
		-sMODULARIZE=1 -sEXPORT_ES6=1 -sALLOW_MEMORY_GROWTH=1 -sSTACK_SIZE=1048576 \
		-sEXPORTED_FUNCTIONS='["_main","_flight_init","_flight_width","_flight_height","_flight_frame","_flight_key","_flight_scroll","_flight_visibility","_flight_collect"]' \
		-o $(WEB_BUILD)/flight.mjs
	cp $(WEB_BUILD)/flight.mjs $(WEB_DIR)/flight-runtime.js
	cp $(WEB_BUILD)/flight.wasm $(WEB_DIR)/flight.wasm
	rm -f $(WEB_DIR).zip
	cd $(WEB_DIR)/.. && zip -r web.zip web

build/demo.ppm: build/ppm
	./build/ppm $@

ppm: build/demo.ppm

.PHONY: promo play-promo check-promo r2ai play-r2ai check-r2ai
check-promo check-r2ai: $(VIT_SOURCES)
	$(V) test examples/playback examples/$(@:check-%=%)

promo: build/promo

play-promo: build/promo
	./build/promo

r2ai: build/r2ai

play-r2ai: build/r2ai
	./build/r2ai

build/promo: $(wildcard examples/promo/*.v lib/v3d/font/*.v) font/alias.v
build/r2ai: $(wildcard examples/r2ai/*.v)
build/promo build/r2ai: $(PLAYBACK_SOURCES)
	@mkdir -p build
	$(V) $(VFLAGS) -o $@ examples/$(@F)
