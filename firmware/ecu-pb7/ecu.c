#include "board.h"
#include "logic.h"
#define cycle_count() CYC
#define data_high() (REG32(B+8)&1u)
#define drive_low() (REG32(B+16)=BIT(16))
#define release_data() (REG32(B+16)=1)
#include "dht11-read.h"
volatile unsigned diag[12];
static void send(unsigned id,unsigned n,unsigned lo,unsigned hi){
 for(unsigned i=0;i<3;i++)if(CAN_TSR&BIT(26+i)){
  unsigned a=0x40006580+16*i;
  REG32(a+4)=n; REG32(a+8)=lo; REG32(a+12)=hi; REG32(a)=(id<<21)|1;
  return;
 }
 diag[11]++;
}
void Reset_Handler(void){
 pins();can_init();
 for(unsigned i=0;i<12;i++)diag[i]=0;
 Car s={0}; welcome_start_init(&s.start,0,false,false);
 unsigned prev=CYC,t=0,last=0,cl=0,scan=0,candidate=0,since=0,k=0,pot=0,old=0,phase=0;
 for(;;){
  unsigned dt=(CYC-prev)/8000;
  if(!dt)continue;
  prev+=dt*8000;t+=dt;
  unsigned press=0;
  if(t-scan>=5){
   scan=t;pot=drive_speed();unsigned x=key();
   if(x!=candidate){candidate=x;since=t;}
   if(t-since>=30 && k!=candidate){k=candidate;press=k;}
  }
  bool ack=false;
  if(REG32(0x4000640c)&3){
   unsigned id=REG32(0x400065b0),n=REG32(0x400065b4)&15,d=REG32(0x400065b8);
   REG32(0x4000640c)=BIT(5);
   if((id&~1u)==(0x200u<<21)&&n==3){
    unsigned result=command(&s,(d>>8)&255,(d>>16)&255,t);
    send(0x201,3,(d&65535)|(result<<16),0);ack=true;diag[10]++;
   }
  }
  step(&s,t,k,press,pot);
  unsigned m=lamps(&s,t);
  REG32(A+16)=((58u&~m)<<16)|m;
  unsigned f=frame(&s);
  if(t-last>=100 || ack || (old>>16)!=(f>>16) || phase!=s.start.phase){
   phase=s.start.phase;last=t;old=f;
   send(0x180,5,f,phase);
   send(0x182,3,s.driver|(s.seat<<8)|(s.belt<<16),0);
  }
  if(t-cl>=2000){
   cl=t;unsigned char data[5]={0};
   unsigned status=read_dht(data);
   unsigned val=(status==DHT_VALID && data[2]<=50 && data[0]<=100)?data[2]|(data[0]<<8):65535;
   diag[6]=status;diag[7]=val;send(0x181,2,val,0);
  }
  diag[0]=t;diag[1]=pot;diag[2]=k;diag[3]=f;diag[4]=phase;diag[5]=m;
  diag[8]=REG32(0x40006418);diag[9]=CAN_MSR;
 }
}
