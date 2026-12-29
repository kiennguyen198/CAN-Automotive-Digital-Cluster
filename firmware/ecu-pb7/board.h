#define CE437_POT_PA0
#include <stdint.h>

#define REG32(address) (*(volatile uint32_t *)(address))
#define BIT(n) (1u << (n))
#define CAN_MCR REG32(0x40006400)
#define CAN_MSR REG32(0x40006404)
#define CAN_TSR REG32(0x40006408)
#define CAN_BTR REG32(0x4000641C)
#define CAN_TIR0 REG32(0x40006580)
#define CAN_TDTR0 REG32(0x40006584)
#define CAN_TDLR0 REG32(0x40006588)
#define CAN_TDHR0 REG32(0x4000658C)

void Reset_Handler(void);
static void fault(void) { for (;;) {} }

__attribute__((section(".isr_vector"), used))
const uintptr_t vectors[] = {
    0x20005000, (uintptr_t)Reset_Handler, (uintptr_t)fault, (uintptr_t)fault
};

static void can_init(void)
{
    REG32(0x40021000) |= BIT(0); // HSI on.
    while (!(REG32(0x40021000) & BIT(1))) {}
    REG32(0x40021004) = 0; // HSI 8 MHz, APB1 divider 1.
    while (REG32(0x40021004) & (3u << 2)) {}

    REG32(0x40021018) |= BIT(0) | BIT(3); // AFIO, GPIOB.
    REG32(0x4002101C) |= BIT(25); // CAN clock.
    REG32(0x40021010) |= BIT(25);
    REG32(0x40021010) &= ~BIT(25);
    REG32(0x40010004) = (2u << 13)|(2u << 24); // Remap CAN to PB8/PB9, keep SWD.
    // PB8 floating input and PB9 alternate-function push-pull, 2 MHz GPIO mode.
    REG32(0x40010C04) = (REG32(0x40010C04) & ~0xFFu) | 0xA8u;

    REG32(0x40010c10)=BIT(8);
    CAN_MCR = BIT(0) | BIT(4) | BIT(6); // Init, one transmit attempt, auto bus-off recovery.
    while (!(CAN_MSR & BIT(0))) {}
    CAN_BTR = (12u << 16) | (1u << 20); // BRP=1, TS1=13, TS2=2: 500 kbit/s.
    
    // 32-bit mask filter: only standard data frames for command 0x200.
    REG32(0x40006600)|=1;
    REG32(0x4000661c)=0;
    REG32(0x4000660c)=1;
    REG32(0x40006604)=0;
    REG32(0x40006614)=0;
    REG32(0x40006640)=0x200u<<21;
    REG32(0x40006644)=0xffe00006u;
    REG32(0x4000661c)=1;
    REG32(0x40006600)&=~1u;
    CAN_MCR &= ~BIT(0);
    // No wait for a disconnected bus.
}

#ifdef CE437_POT_PA0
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
#else
static unsigned drive_speed(void) { return 420u; }
#endif


#define A 0x40010800u
#define B 0x40010c00u
#define CYC REG32(0xe0001004)
static void delay_us(unsigned us) {
    unsigned start=CYC;
    while ((unsigned)(CYC-start)<us*8u) {}
}
static unsigned read_columns(void) {
    const unsigned a = REG32(A+8), b = REG32(B+8);
    return ((b >> 3) & 1u) | (((a >> 15) & 1u) << 1)
              | (((a >> 12) & 1u) << 2) | (((b >> 7) & 1u) << 3); // C3 PA12, C4 PB7.
}
static unsigned key(void) {
    // Released rows: ignore columns already low before scanning a row.
    delay_us(10);
    unsigned idle = read_columns();
    for(unsigned row=0;row<4;row++){
        unsigned pin=BIT(12+row);
        REG32(B+16)=pin<<16;
        delay_us(10);
        unsigned cols=read_columns();
        REG32(B+16)=pin;
        for(unsigned col=0;col<4;col++) if((idle & BIT(col)) && !(cols & BIT(col))) return 1+4*row+col;
    }
    return 0;
}
static void pins(void){

    speed_adc_init();
    REG32(0xe000edfc)|=BIT(24); CYC=0; REG32(0xe0001000)|=1;
    REG32(0x40021018)|=BIT(3);
    const unsigned lamps=BIT(1)|BIT(3)|BIT(4)|BIT(5);
    REG32(0x40021018) |= BIT(0); // Enable AFIO.
    REG32(0x40010004) = (2u << 24)|(2u << 13); // Disable JTAG, keep SWD on PA13/PA14.
    REG32(A+16)=(lamps<<16)|BIT(12)|BIT(15);
    REG32(A)=(REG32(A)&~0x00fff0f0u)|0x00222020u;
    REG32(A+4)=(REG32(A+4)&~0xf00f0000u)|0x80080000u;
    REG32(B+16)=0xf009|BIT(7); // Pull PB3 and PB7 up.
    REG32(B+4)=(REG32(B+4)&0xffffu)|0x66660000u;
    REG32(B)=(REG32(B)&~0xf000f00fu)|0x80008006u;
    }
