# cenario completo: EEPROM virgem -> monitor -> XMODEM do BASIC em C000 -> reset -> autoboot -> BASIC
from term import *
m=read_ihex('/tmp/rel/basic52_c000.hex')
basic=bytes(m.get(0xC000+i,0xFF) for i in range(8185))
t=T()                                  # EEPROM virgem (FF)
t.run(6_000_000,4_000_000); print(repr(t.out()))
t.c.inject(b' ',9600); t.run(500000,200000); t.out()
t.c.fast_tx=True
r=t.xmodem(basic,'L C000'); print('XMODEM:',repr(r))
ok=bytes(t.b.ee[0x4000:0x4000+8185])==basic; print('EEPROM == BASIC:',ok,'avisos:',t.b.warnings[:2])
print(repr(t.send('T\r')))
# reset da placa (mantem a EEPROM): novo T com a EEPROM atual
ee={0x8000+i:v for i,v in enumerate(t.b.ee)}
t2=T(ee); t2.run(8_000_000,4_000_000); print(repr(t2.out()))
t2.c.inject(b' ',9600); t2.run(4_000_000,800000); print(repr(t2.out()))
t2.c.fast_tx=False
print(repr(t2.send('PRINT 22/7, XTAL\r')))
