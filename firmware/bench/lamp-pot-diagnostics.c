#include <stdint.h>

#define REG32(address) (*(volatile uint32_t *)(address))
#define BIT(n) (1u << (n))
void Reset_Handler(void);
static void fault(void) { for (;;) {} }

__attribute__((section(".isr_vector"), used))
const uintptr_t vectors[] = {
    0x20005000, (uintptr_t)Reset_Handler, (uintptr_t)fault, (uintptr_t)fault
};

// STM32F103: 3.3 V potentiometer wiper on PA0, ADC1 channel 0.
static void speed_adc_init(void) {
    REG32(0x40021018) |= BIT(2) | BIT(9);
    REG32(0x40010800) &= ~15u;
    REG32(0x40012410) = 7u;
    REG32(0x40012408) = BIT(0);
    for (volatile unsigned i = 0; i < 100; ++i) {}
    REG32(0x40012408) |= BIT(3);
    while (REG32(0x40012408) & BIT(3)) {}
    REG32(0x40012408) |= BIT(2);
    while (REG32(0x40012408) & BIT(2)) {}
}
static unsigned drive_speed(void) {
    unsigned sum = 0;
    for (unsigned i = 0; i < 8; ++i) {
        REG32(0x40012408) |= BIT(0);
        while (!(REG32(0x40012400) & BIT(1))) {}
        sum += REG32(0x4001244c) & 4095u;
    }
    return (sum * 3000u + 16380u) / 32760u;
}
#define B 0x40010c00u
#define CYC REG32(0xe0001004)
static inline unsigned cycle_count(void) { return CYC; }
static inline unsigned data_high(void) { return REG32(B+8) & 1u; }
static inline void drive_low(void) { REG32(B+16) = BIT(16); }
static inline void release_data(void) { REG32(B+16) = 1; }
static void delay_us(unsigned us) {
    unsigned start = CYC;
    while (CYC - start < us * 8u) {}
}
#include "dht11-read.h"

struct climate_diagnostics {
    enum dht_result status;
    unsigned reads, valid_reads, consecutive_errors;
    unsigned last_good_tick, temperature, humidity;
};
volatile struct climate_diagnostics climate;
static void sample_climate(unsigned tick) {
    unsigned char frame[5] = {0};
    enum dht_result result = read_dht(frame);
    ++climate.reads;
    if (result == DHT_VALID) {
        ++climate.valid_reads;
        climate.last_good_tick = tick;
        climate.temperature = frame[2];
        climate.humidity = frame[0];
        climate.consecutive_errors = 0;
    } else {
        ++climate.consecutive_errors;
    }
    climate.status = result;
}
volatile unsigned speed_tenths, lamp_mask, tick_count;
void Reset_Handler(void) {
    speed_adc_init();
    REG32(0x40021018) |= BIT(3);
    REG32(B+16)=1;
    REG32(B)=(REG32(B)&~15u)|6u;
    REG32(0xe000edfc) |= BIT(24);
    REG32(0xe0001000) |= 1;
    unsigned last_read=CYC;
    climate.status = DHT_WAITING;
    climate.reads = climate.valid_reads = climate.consecutive_errors = 0;
    climate.last_good_tick = climate.temperature = climate.humidity = 0;
    const unsigned mask = BIT(1)|BIT(4)|BIT(3)|BIT(5);
    REG32(0x40010810) = mask << 16;
    REG32(0x40010800) = (REG32(0x40010800) & ~0x00fff0f0u) | 0x00222020u;
    REG32(0xE000E014)=79999;
    REG32(0xE000E018)=0;
    REG32(0xE000E010)=5;
    unsigned elapsed=0, phase=0;
    tick_count=0;
    const unsigned lamps[]={BIT(1),BIT(4),BIT(3),BIT(5)};
    for (;;) {
        speed_tenths=drive_speed();
        lamp_mask=(phase&1)?0:lamps[phase/2];
        REG32(0x40010810)=((mask & ~lamp_mask)<<16)|lamp_mask;
        while (!(REG32(0xE000E010)&BIT(16))) {}
        ++tick_count;
        if ((unsigned)(CYC-last_read)>=48000000u) {
            last_read=CYC;
            sample_climate(tick_count);
        }
        if (++elapsed >= 100-speed_tenths/40) {elapsed=0;phase=(phase+1)%8;}
    }
}



