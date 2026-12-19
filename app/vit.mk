# Use a checkout or installed module first. A fresh build keeps dependencies local.
V_MODULES := $(or $(VMODULES),$(HOME)/.vmodules)
V_SEP := $(if $(filter Windows_NT,$(OS)),;,:)
VIT_LOCAL := $(abspath $(ROOT)/build/deps/vit)
VIT_DIR ?= $(firstword $(wildcard $(ROOT)/vit $(ROOT)/../vit $(addsuffix /vit,$(subst $(V_SEP), ,$(V_MODULES)))) $(VIT_LOCAL))
VIT_SOURCES = $(VIT_DIR)/v.mod $(filter-out %_test.v,$(wildcard $(VIT_DIR)/*.v))
export VMODULES := $(V_MODULES)$(V_SEP)$(abspath $(VIT_DIR)/..)

$(VIT_LOCAL)/v.mod:
	git clone --depth 1 https://github.com/trufae/vit.git "$(@D)"
