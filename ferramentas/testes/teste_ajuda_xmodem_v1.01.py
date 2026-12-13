from term import *
ajuda=open('/tmp/aj/ajuda_mutirao_v1.01.bin','rb').read()
t=T(); t.run(3_000_000,1_500_000); t.out()
t.c.inject(b' ',9600); t.run(500000,200000); t.out()
print(t.xmodem(ajuda,'L B800')[-120:])
o=t.send('? K\r'); print(o)
o2=t.send('C B800 BFFF\r'); print(o2)
print('crc esperado %04X'%crc16(ajuda))
print('RESULTADO','PASS' if 'compara' in o and ('%04X'%crc16(ajuda)) in o2.upper() else 'FAIL')
