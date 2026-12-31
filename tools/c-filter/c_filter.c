/* Filter helpers: byte-class predicates for line-prefix filtering. */
#include <stdint.h>

typedef uint32_t u32;

/* Return 1 when the line starts with the wanted byte, else 0. */
u32 filter_match(u32 byte, u32 want)
{
  if (byte == want)
    return 1u;
  return 0u;
}

/* Return 1 when the line is nonempty and starts with want, else 0. */
u32 filter_keep(u32 len, u32 byte, u32 want)
{
  if (len == 0u)
    return 0u;
  if (byte == want)
    return 1u;
  return 0u;
}

#ifndef C_FILTER_TEST
int main(void)
{
  if (filter_match('a', 'a') != 1u) return 1;
  if (filter_match('a', 'b') != 0u) return 2;
  if (filter_keep(0u, 'a', 'a') != 0u) return 3;
  if (filter_keep(3u, 'a', 'a') != 1u) return 4;
  return 0;
}
#endif
