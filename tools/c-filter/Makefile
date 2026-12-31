LAKE ?= lake
CC ?= cc
CFLAGS ?= -O2 -Wall -Wextra -Werror -std=c11
all: c_filter
c_filter: c_filter.c c_filter.h
	$(CC) $(CFLAGS) -o $@ c_filter.c
test: c_filter
	./c_filter
	$(CC) $(CFLAGS) -DC_FILTER_TEST -o test_c_filter test_c_filter.c c_filter.c
	./test_c_filter
verify:
	cd verification && ./extract.sh && $(LAKE) build && $(LAKE) build Cfilter.AxiomSelftest && $(LAKE) exe cfilter-axioms Cfilter && $(LAKE) exe cfilter-axioms --expect-violation Cfilter.AxiomSelftest
clean:
	rm -f c_filter test_c_filter
.PHONY: all test verify clean
