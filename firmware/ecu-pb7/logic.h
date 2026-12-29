#include "HMI/firmware/welcome_start.h"
enum { HAZ=2, HIGH=4, LEFT=8, RIGHT=16, DOOR=32, LOW=64 };
typedef struct {
 WelcomeStart start;
 unsigned flags,gear,speed,brake,driver,seat,belt;
} Car;
static bool clear(Car *s){return !s->gear && !(s->flags&(HAZ|LEFT|RIGHT));}
static unsigned command(Car *s,unsigned cmd,unsigned v,unsigned now){
 if(v>1)return 1;
 if(cmd==3)return !(v && welcome_start_request(&s->start,now,clear(s)));
 if(cmd==1){
  s->flags &= ~HAZ;
  if(v)s->flags=(s->flags&~(LEFT|RIGHT))|HAZ;
 }else if(cmd==2 && s->start.ignition_on){
  s->flags=(s->flags&~HIGH)|(v?HIGH:0);
 }else return 1;
 return 0;
}
static void step(Car *s,unsigned now,unsigned k,unsigned press,unsigned pot){
 welcome_start_update(&s->start,now,k==4,clear(s));
 if(press==1)command(s,1,!(s->flags&HAZ),now);
 if(!s->start.ignition_on){s->flags&=HAZ;s->brake=s->speed=s->gear=0;return;}
 if(press==2 || press==3){
  unsigned side=press==2?RIGHT:LEFT;
  s->flags=(s->flags&~(LEFT|RIGHT|HAZ))|((s->flags&side)?0:side);
 }
 if(press>=5 && press<=8 && !s->speed && pot<=60)s->gear=press-5;
 if(press==10)s->flags^=DOOR;
 if(press==11)s->flags^=LOW;
 if(press==12)s->flags^=HIGH;
 if(press==13)s->driver=s->driver==2?1:2;
 if(press==14)s->seat=s->seat==2?1:2;
 if(press==15)s->belt=s->belt==2?1:2;
 s->brake=k==9;
 s->speed=(s->brake || pot<=60)?0:s->gear==3?pot:s->gear==1?pot/10:0;
 if(!clear(s))s->start.phase=WELCOME_IDLE;
}
static unsigned lamps(Car *s,unsigned now){
 unsigned f=s->flags;
 unsigned m=(s->brake?8:0)|(s->gear==1?32:0);
 if(welcome_start_lamps_on(&s->start))m|=18;
 if(now%1000<500)m|=((f&(LEFT|HAZ))?2:0)|((f&(RIGHT|HAZ))?16:0);
 return m;
}
static unsigned frame(Car *s){return s->speed|(s->gear<<16)|((s->flags|s->start.ignition_on)<<24);}
