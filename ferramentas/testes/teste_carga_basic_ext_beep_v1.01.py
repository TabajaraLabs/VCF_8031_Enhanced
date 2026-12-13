# cenario completo: EEPROM virgem -> monitor -> XMODEM do BASIC em C000 -> reset -> autoboot -> BASIC
from term import *
m=read_ihex('/tmp/rel/basic52_c000.hex')
basic=open('/tmp/rel/basic52_c000_new.bin','rb').read(); assert len(basic)==8192
t=T()                                  # EEPROM virgem (FF)
t.run(6_000_000,4_000_000); print(repr(t.out()))
t.c.inject(b' ',9600); t.run(500000,200000); t.out()
t.c.fast_tx=True
r=t.xmodem(basic,'L C000'); print('XMODEM:',repr(r))
ok=bytes(t.b.ee[0x4000:0x4000+8192])==basic; print('EEPROM == BASIC:',ok,'avisos:',t.b.warnings[:2])
ext=open('/tmp/extb/ext.bin','rb').read(); r2=t.xmodem(ext,'L E000'); print('XMODEM ext:',repr(r2)); print('ext ok:',bytes(t.b.ee[0x6000:0x6000+len(ext)])==ext)
print(repr(t.send('T\r')))
# reset da placa (mantem a EEPROM): novo T com a EEPROM atual
ee={0x8000+i:v for i,v in enumerate(t.b.ee)}
t2=T(ee); t2.run(8_000_000,4_000_000); print(repr(t2.out()))
t2.run(9_000_000,6_000_000); print(repr(t2.out()))
t2.c.inject(b' ',9600); t2.run(4_000_000,800000); print(repr(t2.out()))
t2.c.fast_tx=False
print(repr(t2.send('PRINT 22/7, XTAL\r')))
r=t2.send('FOO 1\r'); print(repr(r[:120]), len(r))


tog=[]; last=[t2.c.sfr[0x30]>>5&1]; orig=t2.c.step
def st():
    orig()
    v=t2.c.sfr[0x30]>>5&1
    if v!=last[0]: tog.append(t2.c.cyc); last[0]=v
t2.c.step=st
print(repr(t2.send('BEEP 1000,100\r',900000)), len(tog))
print(repr(t2.send('10 BEEP 440,50 : BEEP 880,50 : PRINT \"OK\"\r')))
print(repr(t2.send('RUN\r',900000)), len(tog))
print(repr(t2.send('LCDCHR 12\r')))
