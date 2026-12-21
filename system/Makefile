# Makefile - the programs' images for the board (build/<prog>/<prog>.hex, as sysload.py and sysboard.sh
# load them), each rebuilt by `IMAGE=1 ./sysrun.sh <prog>` (no simulation) when it is older than its
# source or anything it is assembled with.
#
#   make images          every program's image (claude-tests, bcpltests and ../software)
#   make image-<prog>    one
#   make list            the programs, one a line
#   make images-cg       the same compiled by ../compiler (CG=1: build/<prog>.cg/<prog>.hex), and
#   make image-cg-<prog>   one of them
#
# A program is a .sial in ../opc/opc7/claude-tests or ../opc/opc7/bcpltests (made there by the OPC
# makefiles), or a .b or .s in ../software (its .sial made by ../software/Makefile, through sysrun.sh).

OPC  = ../opc
SW   = ../software
NOT  = bcpllib sial-check flt jge0m_mlab_nop streams devices fat heap   # not programs
OPCP = $(basename $(notdir $(wildcard $(OPC)/opc7/claude-tests/*.sial $(OPC)/opc7/bcpltests/*.sial)))
SWP  = $(basename $(notdir $(wildcard $(SW)/*.b $(SW)/*.s)))
PROGS = $(sort $(filter-out $(NOT),$(OPCP) $(SWP)))

# what every program's image is made with: the syslib, this system's part of it and its definitions,
# the translator and the assembler (the ROM's own source only matters to the bitstream)
COMMON = firmware/opc7sys_defs.s firmware/opc7sys_slots.s firmware/opc7sys_plat.s firmware/opc7sys_muldiv.s \
         firmware/opc7sys_real.s firmware/opc7sys_real_cg.s firmware/opc7sys_real_sial.s \
         $(OPC)/bcpl/opc7_syslib.s $(OPC)/bcpl/opc7_muldiv.s $(OPC)/bcpl/sial2opc.py $(OPC)/bcpl/ext_sial.h \
         $(OPC)/include/opc7/macros.s $(OPC)/opc7/opc7asm.py sysimg.py reorder.py sysrun.sh
# a program's own source: ../software's first (its .b with the streams and headers, or its .s), as sysrun.sh
src = $(or $(wildcard $(SW)/$(1).s),$(if $(wildcard $(SW)/$(1).b),$(SW)/$(1).b $(SW)/streams.b $(SW)/devices.b \
        $(SW)/opc7sys.h $(SW)/opc7sys_slots.h $(wildcard $(SW)/$(1).order)),$(firstword $(wildcard $(OPC)/opc7/claude-tests/$(1).sial \
        $(OPC)/opc7/bcpltests/$(1).sial)))

define image
build/$(1)/$(1).hex: $(call src,$(1)) $(COMMON)
	@IMAGE=1 ./sysrun.sh $(1) > /dev/null || { echo "make: no image for $(1)"; exit 1; }
	@echo "image: $(1)"
image-$(1): build/$(1)/$(1).hex
endef
$(foreach p,$(PROGS),$(eval $(call image,$(p))))

# CG=1: compiled by ../compiler from the .b (an assembler program as before)
CGCOMMON = ../compiler/bcplcgopc7.b ../compiler/opc7sched.py ../compiler/Makefile $(OPC)/bcpl/bcpllib.b
cgsrc = $(or $(wildcard $(SW)/$(1).s),$(if $(wildcard $(SW)/$(1).b),$(SW)/$(1).b $(SW)/streams.b $(SW)/devices.b \
          $(SW)/opc7sys.h $(SW)/opc7sys_slots.h $(wildcard $(SW)/$(1).order)),$(patsubst %.sial,%.b,$(call src,$(1))) \
          $(wildcard $(OPC)/opc7/bcpltests/beeblib.b))

define cgimage
build/$(1).cg/$(1).hex: $(call cgsrc,$(1)) $(COMMON) $(CGCOMMON)
	@CG=1 IMAGE=1 ./sysrun.sh $(1) > /dev/null || { echo "make: no compiled image for $(1)"; exit 1; }
	@echo "image (compiled): $(1)"
image-cg-$(1): build/$(1).cg/$(1).hex
endef
$(foreach p,$(PROGS),$(eval $(call cgimage,$(p))))

images: $(foreach p,$(PROGS),build/$(p)/$(p).hex)
images-cg: $(foreach p,$(PROGS),build/$(p).cg/$(p).hex)
list:
	@echo $(PROGS) | tr ' ' '\n'
.PHONY: images images-cg list $(foreach p,$(PROGS),image-$(p) image-cg-$(p))
