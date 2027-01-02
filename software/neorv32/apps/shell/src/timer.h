/*
 * timer.h -- elapsed time from the CPU cycle counter (Zicntr).
 */
#ifndef TIMER_H
#define TIMER_H

#include <stdint.h>

#include <neorv32.h>

static inline uint64_t timer_now(void)
{
    return neorv32_cpu_get_cycle();
}

static inline uint32_t timer_cycles_to_us(uint64_t cycles)
{
    return (uint32_t)((cycles * 1000000ull) / neorv32_sysinfo_clockspeed());
}

#endif /* TIMER_H */
