#include <assert.h>
#include <stdio.h>
#include "logic.h"
int main(void){
 Car c={0};Car *s=&c;
 step(s,1,8,8,3000);assert(frame(s)==0);
 assert(!command(s,3,1,10));
 step(s,970,0,0,0);assert(lamps(s,970)==18);
 step(s,1210,0,0,0);assert(!lamps(s,1210));
 step(s,1390,0,0,0);assert(lamps(s,1390)==18);
 step(s,1970,0,0,0);assert(frame(s)==0x01000000 && !s->start.phase);
 for(unsigned i=0;i<=3000;i++){
  step(s,2000,5,5,0);step(s,2001,8,8,i);
  assert(s->gear==(i<=60?3:0));
  step(s,2002,8,8,0);step(s,2003,0,0,i);
  assert(s->speed==(i<=60?0:i));
  step(s,2004,6,6,i);assert(s->gear==(i<=60?1:3));
  step(s,2005,9,9,i);assert(!s->speed && (lamps(s,2005)&8));
  step(s,2006,6,6,0);assert(lamps(s,2006)==32);
 }
 assert(command(s,3,1,3000));
 step(s,3000,5,5,0);
 for(unsigned i=0;i<256;i++){
  assert(command(s,1,i,3000)==(i>1));
  assert(command(s,2,i,3000)==(i>1));
 }
 assert(lamps(s,3000)==18 && lamps(s,3500)==0);
 step(s,3010,1,1,0);assert(!lamps(s,3010));
 step(s,3020,3,3,0);assert(lamps(s,3020)==2);
 step(s,3030,2,2,0);assert(lamps(s,3030)==16);
 step(s,3040,2,2,0);step(s,3050,4,4,0);step(s,3080,4,0,0);
 assert(!frame(s));
 puts("PASS: power, CAN, indicators, gear and braking, 3001 throttle levels");
}
