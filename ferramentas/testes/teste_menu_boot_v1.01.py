from term import *
m=read_ihex('/tmp/rel/basic52_c000.hex')
ee={a:v for a,v in m.items() if a>=0x8000}
t=T(ee=ee)
# 1) sem tecla: autoboot do slot padrao (C000) apos o menu
t.run(40_000_000,8_000_000); o=t.out(); print(repr(o[-200:]))
t.c.inject(b' ',9600); t.run(5_000_000,600000); print(repr(t.out()))
t.send('PRINT 22/7\r'); 
# 2) tecla '2': inicia slot 2
t2=T(ee=ee); t2.run(8_000_000,2_000_000); t2.out(); 
t2.c.inject(b'2',9600); t2.run(6_000_000,1_000_000); print(repr(t2.out()))
# 3) tecla M: monitor
t3=T(ee=ee); t3.run(8_000_000,2_000_000); t3.out(); t3.c.inject(b'M',9600); t3.run(3_000_000,400000); print(repr(t3.out()))
# 4) slot padrao mudado para 1 (vazio): mensagem
print(repr(t3.send('J 1\r'))); print(repr(t3.send('B\r')))
