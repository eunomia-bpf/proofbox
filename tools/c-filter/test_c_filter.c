#include <assert.h>
#include <stdint.h>
#include "c_filter.h"

int main(void)
{
  assert(filter_match('a', 'a') == 1u);
  assert(filter_match('a', 'b') == 0u);
  assert(filter_keep(0u, 'a', 'a') == 0u);
  assert(filter_keep(1u, 'a', 'a') == 1u);
  assert(filter_keep(1u, 'b', 'a') == 0u);
  assert(filter_match(UINT32_MAX, UINT32_MAX) == 1u);
  assert(filter_match(UINT32_MAX, 0u) == 0u);
  assert(filter_keep(0u, UINT32_MAX, UINT32_MAX) == 0u);
  assert(filter_keep(UINT32_MAX, UINT32_MAX, UINT32_MAX) == 1u);
  assert(filter_keep(UINT32_MAX, 0u, UINT32_MAX) == 0u);
  return 0;
}
