import sys; sys.path.insert(0,'/tmp')
from emu51 import *
from i2cmodel import I2C
m=read_ihex('/tmp/rel/basic52_c000.hex'); e=read_ihex('/tmp/extb/ext.hex')
fl=bytearray([0xFF]*0x2000); fl[0:3]=bytes([0x02,0xC0,0x00])
for v in (3,0xB,0x13,0x1B,0x23,0x2B): fl[v:v+3]=bytes([0x02,0xC0,v])
ee={a:v for a,v in m.items() if a>=0x8000}; ee.update({a:v for a,v in e.items() if a>=0x8000})
b=Board(flash=bytes(fl),eeprom_init=ee); c=CPU(b,ea=1); c.i2c=I2C()
c.run(2_000_000); c.inject(b' ',9600); c.run(3_000_000,quiet_cycles=600000)
tog=[]; last=[c.sfr[0x30]>>5&1]
orig=c.step
def st():
    orig()
    v=c.sfr[0x30]>>5&1
    if v!=last[0]: tog.append(c.cyc); last[0]=v
c.step=st
def cmd(x,n=3_000_000):
    c.inject(x,9600); c.run(len(x)*12000)
    c.run(n,quiet_cycles=1200000)
def meas(f,ms):
    tog.clear(); t=c.text(); cmd(('BEEP %d,%d\r'%(f,ms)).encode(), 40_000_000)
    if len(tog)<3: print(f,ms,'toggles',len(tog), repr(c.text()[len(t):])); return
    per=[tog[i+2]-tog[i] for i in range(0,len(tog)-2,2)]
    avg=sum(per)/len(per); fr=11059200/12/avg
    dur=(tog[-1]-tog[0])*12/11059200*1000
    print('f=%5d ms=%5d -> medido %.1f Hz (%.1f%%), dur %.1f ms, toggles %d, pino final %d'%(f,ms,fr,(fr/f-1)*100,dur,len(tog),last[0]))
for f,ms in ((440,200),(1000,300),(2000,200),(4000,100),(8000,100),(100,200),(40,300)): meas(f,ms)
t=c.text(); cmd(b'BEEP 20,100\r'); print(repr(c.text()[len(t):]))
t=c.text(); cmd(b'BEEP 1000,0\r'); print(repr(c.text()[len(t):]))
t=c.text(); cmd(b'10 BEEP 880,100 : PRINT "FIM"\r'); cmd(b'RUN\r'); print(repr(c.text()[len(t):]))
for x in (b'LCDCLS\r', b'I2CSTOP\r', b'RDSFR\r'):
    t=c.text(); cmd(x); print(x, repr(c.text()[len(t):]))
