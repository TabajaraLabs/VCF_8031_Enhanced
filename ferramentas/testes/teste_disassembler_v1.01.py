import re,sys
from term import *
m=read_ihex('/tmp/rel/basic52_c000.hex')
ee={a:v for a,v in m.items() if a>=0x8000}
t=T(ee); t.run(3_000_000,1_500_000); t.out()
t.c.inject(b' ',9600); t.run(500000,200000); t.out()
t.c.fast_tx=True
addr=0xC000; lines=[]
while addr<0xC000+8185:
    t.pos=len(t.c.text())
    t.c.inject(('U %X FF\r'%addr).encode(),9600)
    t.run(400_000_000,2_000_000)
    ls=[l for l in t.out().splitlines() if re.match(r'^[0-9A-F]{4}: ',l)]
    lines+=ls
    last=ls[-1]; a=int(last[:4],16); nb=len(re.findall(r'\b[0-9A-F]{2}\b',last[6:15]))
    addr=a+nb
open('/tmp/dis_full.txt','w').write('\n'.join(lines))
print(len(lines))
