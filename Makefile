V ?= v
VFLAGS ?= -prod
MODULE_PATH = -path '$(CURDIR)/lib|@vlib|@vmodules'
SOURCES = $(wildcard lib/v3d/*.v examples/demo/*.v) v.mod Makefile

.PHONY: all check native ppm

all: build/native build/demo.ppm

build/native: $(SOURCES) $(wildcard examples/native/*.v)
	@mkdir -p build
	$(V) $(VFLAGS) $(MODULE_PATH) -o $@ examples/native

build/ppm: $(SOURCES) $(wildcard examples/ppm/*.v)
	@mkdir -p build
	$(V) $(VFLAGS) $(MODULE_PATH) -o $@ examples/ppm

check:
	$(V) $(MODULE_PATH) test tests examples/native

native: build/native
	./build/native

build/demo.ppm: build/ppm
	./build/ppm $@

ppm: build/demo.ppm
