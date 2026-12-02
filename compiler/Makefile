# Makefile - the BCPL compiler for the OPC7 system: Martin Richards' front end (from the BCPL
# distribution, BCPLROOT) with this directory's OCODE to OPC7 back end, bcplcgopc7.b, built with
# cintsys; and bcpllib compiled by it, as each program needs it (the calling convention isn't
# the SIAL route's). Work files in build/.
#
#   make                   build/bcplopc7 (the compiler) and build/bcpllib.sched.s
#   make clean
#
# A program: cintsys -c build/bcplopc7 prog.b to prog.cg.s noselst, then
# python3 opc7sched.py prog.cg.s prog.sched.s, then ../opc/bcpl/sial2opc.py --opc7 with the
# syslib (-s) and -a prog.sched.s -a build/bcpllib.sched.s (../system/sysrun.sh with CG=1 does it).

BCPLROOT ?= $(HOME)/bcpl/BCPL/cintcode
OPC = $(abspath ../opc)
B = build

.DELETE_ON_ERROR:

all: $(B)/bcplopc7 $(B)/bcpllib.sched.s

# the driver: the front end and this back end, GET by absolute paths
$(B)/bcplopc7.b: Makefile
	mkdir -p $(B)
	printf 'GET "%s/com/bcplsyn.b"\n.\nGET "%s/com/bcpltrn.b"\n.\nGET "%s/bcplcgopc7.b"\n' \
	  $(BCPLROOT) $(BCPLROOT) $(CURDIR) > $@

$(B)/bcplopc7: $(B)/bcplopc7.b bcplcgopc7.b
	cd $(B) && cintsys -c bcpl bcplopc7.b to bcplopc7 > bcplopc7.log; s=$$?; \
	  if [ $$s != 0 ] || grep -qi error bcplopc7.log; then cat bcplopc7.log; rm -f bcplopc7; exit 1; fi

$(B)/bcpllib.cg.s: $(B)/bcplopc7 $(OPC)/bcpl/bcpllib.b
	cd $(B) && cintsys -c bcplopc7 $(OPC)/bcpl/bcpllib.b to bcpllib.cg.s noselst > bcpllib.log; s=$$?; \
	  if [ $$s != 0 ] || grep -qi error bcpllib.log; then cat bcpllib.log; rm -f bcpllib.cg.s; exit 1; fi

$(B)/bcpllib.sched.s: $(B)/bcpllib.cg.s opc7sched.py
	python3 opc7sched.py $< $@

clean:
	rm -rf $(B)
.PHONY: all clean
