#include <stdint.h>
#define R(a) (*(volatile uint32_t *)(a))
void Reset_Handler(void);
void Fault(void) { while(1) {} }
__attribute__((section(".isr_vector"),used))
const uintptr_t vectors[]={0x20005000,(uintptr_t)Reset_Handler,(uintptr_t)Fault,(uintptr_t)Fault};
static void delay(void) {
 R(0xE000E014)=3999999;
 R(0xE000E018)=0;
 R(0xE000E010)=5;
 while(!(R(0xE000E010)&(1u<<16))) {}
 R(0xE000E010)=0;
}
void Reset_Handler(void) {
 R(0x40021000)|=1;
 while(!(R(0x40021000)&2)) {}
 R(0x40021004)=0;
 R(0x40021018)|=1u<<4;
 R(0x40011004)=(R(0x40011004)&~(15u<<20))|(2u<<20);
 while(1) { R(0x40011010)=1u<<13; delay(); R(0x40011010)=1u<<29; delay(); }
}
