from term import *
import random
t=T(); t.run(3_000_000,1_500_000); t.out()
t.c.inject(b' ',9600); t.run(500000,200000); t.out()
random.seed(1)
data=bytes(random.randrange(256) for _ in range(300))
print('RAM :',repr(t.xmodem(data,'L 2000')))
print(repr(t.send('K 2000 2000 0\r')))
ok=all(t.b.sram[0x2000+i]==data[i] for i in range(300)); print('RAM conteudo ok:',ok)
print('EEPROM:',repr(t.xmodem(data,'L C000')))
ok=all(t.b.ee[0x4000+i]==data[i] for i in range(300)); print('EE conteudo ok:',ok, 'writes',t.b.ee_writes, t.b.warnings[:2])
print(repr(t.send('W 2000 A000 100\r')), all(t.b.ee[0x2000+i]==data[i] for i in range(0x100)) if False else all(t.b.ee[0x2000+i]==t.b.sram[0x2000+i] for i in range(0x100)))
print(repr(t.send('V 1 8123\r')))
