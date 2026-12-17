import sys; sys.path.insert(0,'/tmp'); sys.path.insert(0,'/tmp/sd'); sys.path.insert(0,'/tmp/tst')
from emu51 import *
import re
class B2(Board):
    def write_x(self,a,v):
        a&=0xFFFF
        if 0xA000<=a<0xB800 or 0xC000<=a<0xE000: self.ee[a-0x8000]=v; return
        Board.write_x(self,a,v)
def mon_flash(hexf='/tmp/mon2/mon.hex'):
    m=read_ihex(hexf); return bytes(m.get(i,0xFF) for i in range(0x2000))
def load(hexf):
    m=read_ihex(hexf); return {a:v for a,v in m.items() if a>=0x8000}
class Sys:
    def __init__(s,ee,mk=B2):
        s.b=mk(flash=mon_flash(),eeprom_init=ee); s.c=CPU(s.b,ea=1); s.pos=0
    def run(s,n=3_000_000,q=300000): s.c.run(n,quiet_cycles=q)
    def out(s):
        t=s.c.text()[s.pos:]; s.pos=len(s.c.text()); return t
    def send(s,txt,q=200000):
        for ch in txt.encode():
            s.c.inject(bytes([ch]),9600); s.c.run(12000)
        s.run(20_000_000,q); return s.out()
def start(ee,mk=B2):
    s=Sys(ee,mk); s.run(3_000_000,1_500_000); s.out()
    s.c.inject(b' ',9600); s.run(500000,200000); s.out()
    s.send('B 8000\r',3_000_000)
    return s
