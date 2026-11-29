SRCS   = $(wildcard *.b)
SIALS  = $(patsubst %.b,%.sial,$(SRCS))

%.sial : %.b
	cintsys -c bcpl2sial $< to $*.sial

clean :
	rm -f *~ *sial

all_sial : ${SIALS} 

all : all_sial
