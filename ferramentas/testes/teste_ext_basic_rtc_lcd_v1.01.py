import sys; sys.path.insert(0,'/tmp')
from emu51 import *
from i2cmodel import I2C
m=read_ihex('/tmp/rel/basic52_c000.hex'); e=read_ihex('/tmp/extb/ext.hex')
fl=bytearray([0xFF]*0x2000); fl[0:3]=bytes([0x02,0xC0,0x00])
for v in (3,0xB,0x13,0x1B,0x23,0x2B): fl[v:v+3]=bytes([0x02,0xC0,v])
ee={a:v for a,v in m.items() if a>=0x8000}; ee.update({a:v for a,v in e.items() if a>=0x8000})
b=Board(flash=bytes(fl),eeprom_init=ee); c=CPU(b,ea=1); c.i2c=I2C(); import i2cmodel; c.i2c.lcd=i2cmodel.LCD2()
c.run(2_000_000); c.inject(b' ',9600); c.run(3_000_000,quiet_cycles=600000)
print(repr(c.text()))
def cmd(x,q=600000):
    for ch in x:
        c.inject(bytes([ch]),9600); c.run(30000)
    c.run(6_000_000,quiet_cycles=q)
    t=c.text(); r=t[cmd.pos:]; cmd.pos=len(t); print(repr(r))
cmd.pos=len(c.text())
cmd(b'RTCR (2) H\r'); cmd(b'PRINT H\r')
cmd(b'RTCR (1) M : RTCR (0) S : RTCR (6) Y\r'); cmd(b'PRINT M,S,Y\r')
cmd(b'RTCW (0) 59\r'); cmd(b'RTCW (2) 23\r'); print(c.i2c.log, list(c.i2c.regs[:7]))
cmd(b'I2CSTART\r'); cmd(b'RTCR (99) X\r')
cmd(b'LCDINIT (39) 4004\r',2000000)
cmd(b'5 UO 1\r'); cmd(b'6 PRINT "LINHA0" : LCDPOS (1) 2 : PRINT "L1" : LCDPOS (2) 5 : PRINT "L2 CTL2" : LCDPOS (3) 0 : PRINT "L3"\r'); cmd(b'10 UO 1\r'); cmd(b'20 PRINT "OI",12\r'); cmd(b'30 UO 0\r'); cmd(b'RUN\r',3000000); cmd(b'PRINT MTOP\r')
c.run(30_000_000); print(repr(c.text()[-80:]))
[print(l) for l in c.i2c.lcd.text(40)]
import collections
pcs=collections.Counter()
for _ in range(400):
    c.run(137); pcs[c.pc]+=1
print(pcs.most_common(6), hex(c.sp) if hasattr(c,'sp') else '')
