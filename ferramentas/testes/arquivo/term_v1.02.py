import sys; sys.path.insert(0,'/tmp')
from emu51 import *
def crc16(d):
    c=0
    for b in d:
        c^=b<<8
        for _ in range(8): c=((c<<1)^0x1021)&0xFFFF if c&0x8000 else (c<<1)&0xFFFF
    return c
class T:
    def __init__(s, ee=None, hexf='/tmp/mon2/mon.hex'):
        m=read_ihex(hexf); fl=bytes(m.get(i,0xFF) for i in range(0x2000))
        s.b=Board(flash=fl,eeprom_init=ee or {}); s.c=CPU(s.b,ea=1); s.pos=0
    def run(s,n=3_000_000,q=300000): s.c.run(n,quiet_cycles=q)
    def out(s):
        t=s.c.text()[s.pos:]; s.pos=len(s.c.text()); return t
    def send(s,txt,q=300000):
        for ch in txt.encode():
            s.c.inject(bytes([ch]),9600); s.c.run(12000)
        s.run(3_000_000,q); return s.out()
    def xmodem(s,data,dest_cmd):
        s.c.inject(b'\r',9600)
        for ch in (dest_cmd+'\r').encode():
            s.c.inject(bytes([ch]),9600); s.c.run(12000)
        s.run(3_000_000,150000)
        o=s.out(); assert 'XMODEM' in o,o
        # esperar 'C'
        s.run(6_000_000,100000)
        data=data+b'\x1a'*((-len(data))%128); blk=1; res=''
        for i in range(0,len(data),128):
            d=data[i:i+128]; cr=crc16(d)
            pk=bytes([1,blk,255-blk])+d+bytes([cr>>8,cr&255])
            s.pos=len(s.c.text())
            for x in pk:
                s.c.inject(bytes([x]),9600); s.c.run(10000)
            s.run(2_000_000,60000)
            r=s.out()
            if '\x06' not in r: return 'sem ACK blk %d: %r'%(blk,r)
            blk=(blk+1)&255
        s.c.inject(b'\x04',9600); s.run(3_000_000,100000)
        return s.out()
