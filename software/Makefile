SRCS   = $(wildcard *.b)
SIALS  = $(patsubst %.b,%.sial,$(SRCS))

# a program's SIAL; the headers too, as most programs GET them
%.sial : %.b opc7sys.h opc7sys_slots.h
	cintsys -c bcpl2sial $< to $*.sial

clean :
	rm -f *~ *sial

all_sial : ${SIALS} 

all : all_sial
