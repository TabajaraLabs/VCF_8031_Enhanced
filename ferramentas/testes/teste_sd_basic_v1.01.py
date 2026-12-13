import sys; sys.path.insert(0,'/tmp'); sys.path.insert(0,'/tmp/sd')
from emu51 import *; from fatimg import *; from sdmodel import SD
from i2cmodel import I2C
kind=int(sys.argv[1]); spc=int(sys.argv[2]); sdhc=(len(sys.argv)<4)
tot=40960 if kind==16 else (70000 if spc==1 else 600000)
im=make_fs(kind=kind,total=tot,spc=spc,files={'LEIAME.TXT':b'abc'*100})
m=read_ihex('/tmp/rel/basic52_c000.hex'); e=read_ihex('/tmp/extb/ext_sd.hex')
fl=bytearray([0xFF]*0x2000); fl[0:3]=bytes([0x02,0xC0,0x00])
for v in (3,0xB,0x13,0x1B,0x23,0x2B): fl[v:v+3]=bytes([0x02,0xC0,v])
ee={a:v for a,v in m.items() if a>=0x8000}; ee.update({a:v for a,v in e.items() if a>=0x8000})
b=Board(flash=bytes(fl),eeprom_init=ee); c=CPU(b,ea=1); c.i2c=I2C(); c.sd=SD(im,sdhc=sdhc)
c.run(2_000_000); c.inject(b' ',9600); c.run(3_000_000,quiet_cycles=600000)
spmax=[0]
o=c.step
def cmd(x,limit=400_000_000):
    t0=len(c.text()); c.inject(x,9600); c.run(len(x)*12000)
    start=c.cyc
    while c.cyc-start<limit:
        c.run(500000)
        if c.text().rstrip().endswith('>') and c.text()[t0:].count('\n')>=1 and c.cyc-start>1_500_000: break
    return c.text()[t0:]
for l in sys.argv[3 if not len(sys.argv)<4 else 3:] if False else []: pass
sp=[0]
_o=c.step
def _st():
    _o()
    v=c.sfr[0x01]
    if v>sp[0]: sp[0]=v
c.step=_st
script=[b'10 PRINT "OLA"\r',b'20 FOR I=1 TO 3 : PRINT I : NEXT I\r',b'30 END\r',b'SAVE "T1"\r',b'FILES\r',b'NEW\r',b'LIST\r',b'LOAD "T1"\r',b'LIST\r',b'RUN\r',b'SAVE "T1.BAS"\r',b'LOAD "NAOTEM"\r',b'LOAD "LEIAME.TXT"\r',b'LIST\r',b'SAVE T2\r',b'KILL "T1"\r',b'FILES\r']
for s in script:
    out=cmd(s); print(repr(out))
print(read_files(im).keys(), fsck(im),'SP max',hex(sp[0]))
