from term import *
import sys
m=read_ihex('/tmp/rel/basic52_c000.hex'); e=read_ihex('/tmp/extb/ext.hex')
ee={a:v for a,v in m.items() if a>=0x8000}; ee.update({a:v for a,v in e.items() if a>=0x8000})
t=T(ee=ee); t.c.i2c=__import__('i2cmodel').I2C()
t.run(30_000_000,3_000_000); print(repr(t.out()))
print(repr(t.send('\r')))
print(repr(t.send('J 2 BASIC-52 V1.31\r')))
print(repr(t.send('J 3 EXTENSAO RTC/LCD\r')))
print(repr(t.send('J\r')))
print(repr(t.send('J 3\r'))); print(repr(t.send('J\r')))
print(repr(t.send('J 2\r')))
print(repr(t.send('P\r')))
