#ifndef C_FILTER_H
#define C_FILTER_H
#include <stdint.h>
typedef uint32_t u32;
u32 filter_match(u32 byte, u32 want);
u32 filter_keep(u32 len, u32 byte, u32 want);
#endif
