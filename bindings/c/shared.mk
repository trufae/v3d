BUILD_DIR ?= build
PREFIX ?= /usr/local
V3D_BINDINGS = $(filter-out %_test.c.v,$(wildcard bindings/c/*.v))
V3D_VERSION = $(shell sed -n "s/^[[:space:]]*version: '\([^']*\)'.*/\1/p" v.mod)
V3D_PC = $(BUILD_DIR)/v3d.pc
V3D_PREFIX = $(DESTDIR)$(PREFIX)
V3D_OS ?= $(if $(filter Windows_NT,$(OS)),Windows_NT,$(shell uname -s))

ifeq ($(V3D_OS),Windows_NT)
V3D_LIB_NAME = v3d.dll
V3D_EXE_EXT = .exe
V3D_EXPORTS = $(BUILD_DIR)/v3d.def
V3D_EXPORT_BEGIN = LIBRARY v3d.dll\nEXPORTS
V3D_LIB_FLAGS = '"$(abspath $(V3D_EXPORTS))" -Wl,--exclude-all-symbols,--out-implib,"$(abspath $(BUILD_DIR))/libv3d.dll.a"'
ifeq ($(wildcard $(BUILD_DIR)/libv3d.dll.a),)
.PHONY: v3d-import-library-missing
V3D_LIB_INPUTS = v3d-import-library-missing
endif
else
V3D_EXPORTS = $(BUILD_DIR)/v3d.exports
V3D_PC_RPATH = -Wl,-rpath,$${libdir}
ifeq ($(V3D_OS),Darwin)
V3D_LIB_NAME = libv3d.dylib
V3D_EXPORT_PREFIX = _
V3D_LIB_FLAGS = '-Wl,-install_name,@rpath/$(V3D_LIB_NAME) -Wl,-exported_symbols_list,"$(abspath $(V3D_EXPORTS))"'
V3D_RPATH = -Wl,-rpath,@loader_path
else
V3D_LIB_NAME = libv3d.so
V3D_EXPORT_BEGIN = { global:
V3D_EXPORT_SUFFIX = ;
V3D_EXPORT_END = local: *; };
V3D_LIB_FLAGS = '-Wl,-soname,$(V3D_LIB_NAME) -Wl,--version-script="$(abspath $(V3D_EXPORTS))"'
V3D_RPATH = -Wl,-rpath,'$$ORIGIN'
endif
endif

V3D_LIBRARY = $(BUILD_DIR)/$(V3D_LIB_NAME)
V3D_SMOKE = $(BUILD_DIR)/v3d-c-smoke$(V3D_EXE_EXT)
V3D_THREADS = $(BUILD_DIR)/v3d-c-threads$(V3D_EXE_EXT)
V3D_EXAMPLE = $(BUILD_DIR)/v3d-c-render$(V3D_EXE_EXT)

.PHONY: lib shared test-lib test-shared c-example install install-lib
lib shared: $(V3D_LIBRARY)

# Restrict the public API to the binding functions. V may additionally mark
# its interface table for export on macOS and Windows.
$(V3D_EXPORTS): $(V3D_BINDINGS) bindings/c/dll.h bindings/c/context.h bindings/c/shared.mk
	@mkdir -p "$(@D)"
	@{ printf '$(V3D_EXPORT_BEGIN)\n'; \
	   sed -n "s/^@\[export:[[:space:]]*'\(v3d_[a-z0-9_]*\)']/$(V3D_EXPORT_PREFIX)\1$(V3D_EXPORT_SUFFIX)/p" $(V3D_BINDINGS); \
	   printf '$(V3D_EXPORT_END)\n'; } > "$@"

$(V3D_LIBRARY): $(V3D_EXPORTS) $(V3D_LIB_INPUTS) $(wildcard lib/v3d/*.v lib/v3d/obj/*.v lib/v3d/gltf/*.v lib/v3d/image/*.v) $(VIT_SOURCES) image/alias.v obj/alias.v gltf/alias.v v3d/alias.v v.mod Makefile
	$(V) $(VFLAGS) -cc "$(CC)" -d no_segfault_handler -ldflags $(V3D_LIB_FLAGS) -shared -o "$@" bindings/c

$(V3D_SMOKE): tests/shared/smoke.c
$(V3D_EXAMPLE): examples/c/render.c
$(V3D_THREADS): tests/shared/threads.c
ifneq ($(V3D_OS),Windows_NT)
$(V3D_THREADS): LDLIBS += -pthread
endif
$(V3D_SMOKE) $(V3D_THREADS) $(V3D_EXAMPLE): include/v3d.h $(V3D_LIBRARY)
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c99 -Wall -Wextra -Werror -Iinclude $(filter %.c,$^) \
		$(LDFLAGS) -L"$(BUILD_DIR)" -lv3d $(V3D_RPATH) $(LDLIBS) -o "$@"

test-lib test-shared: $(V3D_SMOKE) $(V3D_THREADS)
	$(V) -cc "$(CC)" test bindings/c
	"$(V3D_SMOKE)" "$(BUILD_DIR)"
	"$(V3D_THREADS)"

c-example: $(V3D_EXAMPLE)
	"$(V3D_EXAMPLE)" "$(BUILD_DIR)/v3d-c.ppm"

$(V3D_PC): v3d.pc.in v.mod bindings/c/shared.mk
	@mkdir -p "$(@D)"
	sed -e 's|@version@|$(V3D_VERSION)|' -e 's|@rpath@|$(V3D_PC_RPATH)|' "$<" > "$@"

install install-lib: $(V3D_LIBRARY) $(V3D_PC)
	install -d "$(V3D_PREFIX)/include" "$(V3D_PREFIX)/lib/pkgconfig"
	install -m 644 include/v3d.h "$(V3D_PREFIX)/include"
	install -m 644 "$(V3D_PC)" "$(V3D_PREFIX)/lib/pkgconfig"
ifeq ($(V3D_OS),Windows_NT)
	install -d "$(V3D_PREFIX)/bin"
	install -m 755 "$(V3D_LIBRARY)" "$(V3D_PREFIX)/bin"
	install -m 644 "$(BUILD_DIR)/libv3d.dll.a" "$(V3D_PREFIX)/lib"
else
	install -m 755 "$(V3D_LIBRARY)" "$(V3D_PREFIX)/lib"
endif
