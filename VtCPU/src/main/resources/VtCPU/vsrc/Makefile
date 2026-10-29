#########################################################################################
# Generate ONE self-contained, namespace-prefixed SystemVerilog blob from the cva6
# submodule, for VtCPUBlackbox's addPath.
#
# Mechanism is the original VtCPU one: concatenate the Flist selection, inline the
# `include directives, then apply TWO self-computed rename passes that prefix every
# identifier and every macro the blob DECLARES with VtCPU_. That is what makes the blob
# hermetic -- two cores can be elaborated in one compilation unit without colliding, and
# the blob cannot be shadowed by a stock cva6 in the same flist.
#
# Difference from the original: the source list is READ FROM THE FLIST at make time
# instead of being hand-listed here. The original hand-listed ~200 paths and required
# them to stay in sync with cva6/Flist.* by hand; the Flist is the source of truth and
# now lives in the submodule, so parsing it removes the drift.
#
#   make            -> VtCPU.preprocessed.sv       (simulation, PULP behavioral tc_sram)
#   make fpga       -> VtCPU.fpga.preprocessed.sv  (Xilinx xpm_memory tc_sram)
#   make clean
#########################################################################################
# vsrc is at generators/VtCPU/src/main/resources/VtCPU/vsrc -> 7 levels up = chipyard root,
# exactly like stock cva6 (both nest one dir under resources/).
base_dir=$(abspath ../../../../../../..)
vsrc_dir=$(abspath .)
cva6_dir=$(vsrc_dir)/cva6

# The DEFAULT output name must stay VtCPU.preprocessed.sv -- VtCPUBlackbox's addPath
# depends on it, and that is the only blob chipyard elaboration ever sees. `?=` so the
# fpga target can redirect without renaming the default.
PREPROC_VERILOG ?= $(vsrc_dir)/VtCPU.preprocessed.sv

# Build list. ${CVA6_REPO_DIR} inside it resolves to $(cva6_dir).
FLIST ?= $(cva6_dir)/Flist.core_flat

# tc_sram implementation. DEFAULT = PULP behavioral/ASIC model (correct for sim; NOT
# Vivado-synthesizable on non-byte-multiple widths like the 45-bit icache tag). The fpga
# target overrides this to cva6's Xilinx XPM variant, which byte-aligns internally.
TC_SRAM_DEFAULT = $(cva6_dir)/vendor/pulp-platform/tech_cells_generic/src/rtl/tc_sram.sv
TC_SRAM_FILE   ?= $(TC_SRAM_DEFAULT)

.PHONY: default clean fpga
default: $(PREPROC_VERILOG)

# FPGA-synthesizable variant: identical to the default blob except tc_sram's body is the
# Xilinx implementation. Emitted as a SEPARATE file so it never enters the Scala addPath
# resource graph (no duplicate VtCPU_tc_sram) and simulation is untouched. Consumed only
# by board flows that read it by explicit path.
fpga:
	$(MAKE) \
	  TC_SRAM_FILE=$(cva6_dir)/vendor/pulp-platform/tech_cells_generic/src/fpga/tc_sram_xilinx.sv \
	  PREPROC_VERILOG=$(vsrc_dir)/VtCPU.fpga.preprocessed.sv

#########################################################################################
# Flist parsing. Order is load-bearing (packages before users), so the Flist order is
# preserved exactly; only the tc_sram entry is substituted in place, keeping its position.
FLIST_VSRCS = $(shell sed -e 's|$${CVA6_REPO_DIR}|$(cva6_dir)|g' $(FLIST) | \
                grep -E '\.s?v$$' | grep -v '^[[:space:]]*//' | grep -v '^[[:space:]]*+')
ALL_VSRCS   = $(patsubst $(TC_SRAM_DEFAULT),$(TC_SRAM_FILE),$(FLIST_VSRCS))

INC_DIR_LIST = $(shell sed -e 's|$${CVA6_REPO_DIR}|$(cva6_dir)|g' $(FLIST) | \
                 grep '^+incdir+' | sed 's|^+incdir+||')
INC_DIRS = $(INC_DIR_LIST)

#########################################################################################
# Defines baked into the blob. This set matches the blob currently committed here.
#
# Note for a VCS flow: the original Makefile deliberately dropped VERILATOR from this set,
# because with VERILATOR defined the real cva6 instruction tracer is compiled out and only
# the mock tracer remains -- whose $sformat(fn, "trace_hart_%0.0f.dasm", hart_id_i) runs in
# an `initial` block at t=0, before hart_id_i has propagated, so every hart opens the SAME
# file. Dropping VERILATOR re-activates the real tracer (each hart gets its own log) and
# requires PASS A below to also prefix class/function declarations, which it does.
EXTRA_PREPROC_DEFINES ?=
PREPROC_DEFINES ?= \
	VERILATOR \
	SRAM_NO_INIT \
	DISABLE_TRACER \
	$(EXTRA_PREPROC_DEFINES)

PREPROC_SCRIPT = $(base_dir)/scripts/insert-includes.py

$(PREPROC_VERILOG): $(ALL_VSRCS) $(FLIST)
	@test -f $(FLIST) || { echo "ERROR: Flist not found: $(FLIST) (is the cva6 submodule initialized?)"; exit 1; }
	@test -x $(PREPROC_SCRIPT) || test -f $(PREPROC_SCRIPT) || { echo "ERROR: $(PREPROC_SCRIPT) not found -- run from inside a chipyard checkout"; exit 1; }
	mkdir -p $(dir $(PREPROC_VERILOG))
	rm -f def.v undef.v combined.sv
	$(foreach def,$(PREPROC_DEFINES),echo "\`define $(def)" >> def.v; )
	$(foreach def,$(PREPROC_DEFINES),echo "\`undef $(def)" >> undef.v; )
	cat def.v $(ALL_VSRCS) undef.v > combined.sv
	# Remove problematic temporary include lines in a portable way (no in-place sed)
	sed -e '/l15.tmp.h/d' -e '/define.tmp.h/d' combined.sv > combined.sv.stripped && mv combined.sv.stripped combined.sv
	$(PREPROC_SCRIPT) combined.sv $@ $(INC_DIRS)
	# --- VtCPU namespace-prefix rename (permanent collision hygiene) ---------------
	# TWO complementary, self-computed passes make the blob fully HERMETIC in a joint
	# elaboration with stock cva6 tiles (a single compilation unit => ONE shared macro
	# namespace AND one shared type namespace). Both sets are COMPUTED from the
	# just-generated $@ itself, NOT from static lists nor the pristine Flist, so they
	# self-adjust with the selection. temp-file style (no in-place sed); sort -u =>
	# deterministic, byte-idempotent.
	#
	# PASS A -- every top-level SV identifier this blob DECLARES
	# (module / package / interface / class / function).
	# \<..\> (GNU sed whole-word) renames the declaration AND every reference
	# (instantiation / import / TYPE:: / port-type usage, incl. package refs riscv:: /
	# ariane_pkg:: / config_pkg:: wherever they appear, even inside macro bodies) while
	# leaving identifiers that merely share a prefix untouched (alu vs simd_alu, mult vs
	# multiplier). Top-level PORT names are never in this set, so the blackbox port list is
	# unchanged. The whole-word rename also fixes `endclass : NAME` / `endfunction : NAME`
	# end-labels for free.
	# Extraction notes (do not "simplify"):
	#   - class: the name is field 2 (`class NAME #(...)`), same shape as module/package.
	#   - function: the name is the LAST identifier before the '(' -- field 2 is the RETURN
	#     TYPE (`function string printPCexpr(...)`). A naive $$2 would rename the KEYWORD
	#     `string` blob-wide. The [^(;]* guard also keeps this to single-line declarations.
	grep -hoE '^(module|package|interface|class)[[:space:]]+[A-Za-z_][A-Za-z0-9_]*' $@ | awk '{print $$2}' > $@.decls.raw
	grep -hE '^function[[:space:]][^(;]*[(;]' $@ | sed -E 's/[(;].*$$//; s/[[:space:]]+$$//; s/^.*[^A-Za-z0-9_]//' >> $@.decls.raw
	sort -u $@.decls.raw > $@.decls
	awk '{print "s/\\<" $$0 "\\>/VtCPU_" $$0 "/g"}' $@.decls > $@.decls.sed
	sed -f $@.decls.sed $@ > $@.renamed && mv $@.renamed $@
	# PASS B -- EVERY preprocessor MACRO this blob `define`s, as a first-class category.
	# For each such NAME, prefix the `define, EVERY `ifdef/`ifndef/`elsif/`undef guard, AND
	# every `NAME expansion. This closes the bug class where a stock same-named macro -- a
	# type macro or an include GUARD -- sits earlier in the flist, defines the name first,
	# and thereby shadows the blob's expansion or pre-satisfies its `ifndef so the whole
	# block INCLUDING its own `define is skipped => "Undefined macro" at use sites.
	# MACRO-CONTEXT-ONLY patterns are used so a BARE RTL token that merely equals a macro
	# name (FF, ASSERT, ID_T, ...) is NEVER touched. Macros the blob only USES but does not
	# `define (SYNTHESIS, XSIM, PITON_ARIANE, SPIKE_TANDEM, FPGA_TARGET_*, ...) are left
	# BARE on purpose so they still resolve against the tool/harness.
	grep -hoE '`define[[:space:]]+[A-Za-z_][A-Za-z0-9_]*' $@ | awk '{print $$2}' | sort -u > $@.macros
	awk '{ n=$$0; printf "s/`%s\\>/`VtCPU_%s/g\n", n, n; printf "s/\\(`\\(define\\|ifdef\\|ifndef\\|elsif\\|undef\\)[[:space:]]\\+\\)%s\\>/\\1VtCPU_%s/g\n", n, n }' $@.macros > $@.macros.sed
	sed -f $@.macros.sed $@ > $@.renamed && mv $@.renamed $@
	rm -f $@.decls.raw $@.decls $@.decls.sed $@.macros $@.macros.sed
	rm -rf combined.sv def.v undef.v

clean:
	rm -rf $(PREPROC_VERILOG)
