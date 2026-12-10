SRCS   = $(wildcard *.b)
SIALS  = $(patsubst %.b,%.sial,$(SRCS))

# a failed compile's output (cintsys leaves an empty .sial) is removed, or it would seem up to date
.DELETE_ON_ERROR:

# a program's SIAL; the headers too, as most programs GET them
%.sial : %.b opc7sys.h opc7sys_slots.h
	cintsys -c bcpl2sial $< to $*.sial

# those that GET more headers
cli.sial : fm.h edit.h
basic.sial : basicplat.h edit.h

clean :
	rm -f *~ *sial

all_sial : ${SIALS} 

all : all_sial
