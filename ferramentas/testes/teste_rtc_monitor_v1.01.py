from term import *
t=T(); t.c.i2c=__import__('i2cmodel').I2C()
t.run(10_000_000,2_000_000); t.c.inject(b'M',9600); t.run(3_000_000,400000); t.out()
print(repr(t.send('@\r')))
print(repr(t.send('@ 2359\r'))); print(repr(t.send('@\r')))
print(repr(t.send('@ 1045 1312 26\r'))); print(repr(t.send('@\r')))
print(list(t.c.i2c.regs[:7]))
t2=T(); t2.run(10_000_000,2_000_000); t2.c.inject(b'M',9600); t2.run(3_000_000,400000); t2.out(); print(repr(t2.send('@\r')))
