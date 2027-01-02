/*
 * memtest.h -- scratch RAM test.
 */
#ifndef MEMTEST_H
#define MEMTEST_H

#include <stdint.h>

/*
 * Test SCRATCH_BASE..SCRATCH_END for `passes` passes (0 = until Ctrl-C).
 * Returns the total number of errors; Ctrl-C stops early.
 */
uint32_t memtest_run(uint32_t passes);

#endif /* MEMTEST_H */
