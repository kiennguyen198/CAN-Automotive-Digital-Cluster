#define CE437_POT_PA0 1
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
    REG32(0x40010004) = 2u << 13; // Remap CAN to PB8/PB9, keep SWD.
    // PB8 floating input and PB9 alternate-function push-pull, 2 MHz GPIO mode.
    REG32(0x40010C04) = (REG32(0x40010C04) & ~0xFFu) | 0xA4u;

    CAN_MCR = BIT(0) | BIT(4) | BIT(6); // Init, one transmit attempt, auto bus-off recovery.
    while (!(CAN_MSR & BIT(0))) {}
    CAN_BTR = (12u << 16) | (1u << 20); // BRP=1, TS1=13, TS2=2: 500 kbit/s.
    CAN_MCR &= ~BIT(0);
    while (CAN_MSR & BIT(0)) {}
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

static void send_drive_frame(void)
{
    if (!(CAN_TSR & BIT(26)))
        return;

    CAN_TIR0 = 0x180u << 21; // Standard 11-bit data frame.
    CAN_TDTR0 = 4;
    CAN_TDLR0 = drive_speed() | (3u << 16) | (1u << 24); // Bench node in D with ignition on.
    CAN_TDHR0 = 0;
    CAN_TIR0 |= BIT(0); // Request transmit.
}

#define A 0x40010800u
#define B 0x40010c00u
#define CYC REG32(0xe0001004)
volatile unsigned speed_tenths, last_key, presses, dht_ok, humidity, temperature;
static void delay_us(unsigned us) {
    unsigned start=CYC;
    while ((unsigned)(CYC-start)<us*8u) {}
}
static int pulse(unsigned level) {
    unsigned start=CYC;
    while ((REG32(B+8)&1u)==level) {
        if ((unsigned)(CYC-start)>8*150) return -1;
    }
    return (unsigned)(CYC-start)/8;
}
static int climate(void) {
    unsigned char data[5]={0};
    REG32(B+16)=BIT(16); // PB0 open drain, drive low
    delay_us(19000);
    REG32(B+16)=1;
    if (pulse(1)<0 || pulse(0)<0 || pulse(1)<0) return 0;
    for(unsigned i=0;i<40;i++){
        if(pulse(0)<0) return 0;
        int high=pulse(1);
        if(high<0) return 0;
        data[i/8]=(data[i/8]<<1)|(high>45);
    }
    if((unsigned char)(data[0]+data[1]+data[2]+data[3])!=data[4]) return 0;
    humidity=data[0]; temperature=data[2]; return 1;
}
static unsigned read_columns(void) {
    const unsigned a = REG32(A+8), b = REG32(B+8);
    return ((b >> 3) & 1u) | (((a >> 15) & 1u) << 1)
              | (((a >> 12) & 1u) << 2) | (((a >> 11) & 1u) << 3);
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
void Reset_Handler(void) {
    speed_adc_init();
    REG32(0xe000edfc)|=BIT(24); CYC=0; REG32(0xe0001000)|=1;
    REG32(0x40021018)|=BIT(3);
    const unsigned lamps=BIT(1)|BIT(3)|BIT(4)|BIT(5);
    REG32(0x40021018) |= BIT(0); // Enable AFIO.
    REG32(0x40010004) = 2u << 24; // Disable JTAG, keep SWD on PA13/PA14.
    REG32(A+16)=(lamps<<16)|BIT(11)|BIT(12)|BIT(15);
    REG32(A)=(REG32(A)&~0x00fff0f0u)|0x00222020u;
    REG32(A+4)=(REG32(A+4)&~0xf00ff000u)|0x80088000u;
    REG32(B+16)=0xf009; // Release rows and DHT; pull PB3 up.
    REG32(B+4)=(REG32(B+4)&0xffffu)|0x66660000u;
    REG32(B)=(REG32(B)&~0xf00fu)|0x8006u;
    last_key=presses=dht_ok=humidity=temperature=0;
    unsigned pending=0,stable=0,count=0,mode=0,last_read=CYC;
    for(;;){
        speed_tenths=drive_speed();
        unsigned k=key();
        if(k!=pending){pending=k;count=0;}
        else if(count<3)count++;
        if(count==3 && stable!=k){
            stable=k;
            if(k){last_key=k; presses++; mode=(k==mode)?0:k;}
        }
        unsigned on=0;
        if((CYC/4000000u)%2==0){
            if(mode==1 || mode==3)on|=BIT(1);
            if(mode==2 || mode==1)on|=BIT(4);
            if(mode==1)on|=BIT(3); // S1: hazard; S3: left indicator
        }
        if(mode==4)on|=BIT(5);
        REG32(A+16)=((lamps & ~on)<<16)|on;
        if((unsigned)(CYC-last_read)>=16000000u){last_read=CYC;dht_ok=climate();}
        delay_us(10000);
    }
}
