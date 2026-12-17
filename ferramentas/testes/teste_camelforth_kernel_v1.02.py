from term import *
import sys
img=open('/tmp/cfo/c.bin','rb').read()[0x8000:0x8000+0x2000] if False else None
# c.bin gerado com base 0: usa hex
def rdhex(f):
    m={}
    for l in open(f):
        l=l.strip()
        if l.startswith(':') and l[7:9]=='00':
            c=int(l[1:3],16);a=int(l[3:7],16)
            for i in range(c): m[a+i]=int(l[9+2*i:11+2*i],16)
    return m
sys.path.insert(0,'/tmp');from emu51 import read_ihex
ee={a:v for a,v in read_ihex('/tmp/cfx/full.hex').items() if a<0xA000}
t=T(ee=ee); t.run(3_000_000,1_500_000); t.out()
t.c.inject(b' ',9600); t.run(500000,200000); t.out()
def c(cmd,q=3_000_000):
    o=t.send(cmd+'\r',q); print('>>',cmd,'\n',o); return o
o=c('B 8000',6_000_000)
ok='CamelForth' in o
o=c('1 2 + .'); ok&='3' in o
o=c(': QUAD DUP * DUP * ; 3 QUAD .'); ok&='81' in o
o=c('HEX FF . DECIMAL 100 7 / . 100 7 MOD .'); ok&=('255' in o or 'FF' in o)
o=c('HERE U.'); 
o=c('WORDS',8_000_000); ok&='DUP' in o
o=c(': T1 10 0 DO I . LOOP ; T1'); ok&='0 1 2 3 4 5 6 7 8 9' in o
o=c(': FAT DUP 2 < IF DROP 1 ELSE DUP 1- RECURSE * THEN ; 7 FAT .'); ok&='5040' in o
o=c('VARIABLE V 1234 V ! V @ .'); ok&='1234' in o
o=c(': K CREATE , DOES> @ 2* ; 21 K FORTY2 FORTY2 .'); ok&='42' in o
o=c(': OLA ." ola Mutirao" CR S" abc" TYPE ; OLA'); ok&='ola Mutirao' in o and 'abc' in o
o=c('-5 ABS . 1000 3 * . 65535 U. -1 U.'); ok&='65535' in o
o=c('DEPTH . 1 2 3 .S'); ok&='1 2 3' in o or '<3>' in o
o=c('HEX 6000 10 DUMP DECIMAL',2_000_000)
o=c('7D00 C@ .',1_000_000)
o=c('BYE',3_000_000)
print('RESULTADO','PASS' if ok else 'FAIL')
