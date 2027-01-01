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
	cd verification && $(LAKE) build
	cd verification && $(LAKE) env lean "$(CURDIR)/verification/CheckSource.lean"
	cd verification && $(LAKE) exe cfilter-axioms Cfilter
	cd verification && $(LAKE) build Cfilter.AxiomSelftest
	cd verification && $(LAKE) exe cfilter-axioms --expect-violation Cfilter.AxiomSelftest
clean:
	rm -f c_filter test_c_filter
.PHONY: all test verify clean
