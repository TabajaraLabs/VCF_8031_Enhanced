import sys
sys.path.insert(0,'/tmp/tst'); sys.path.insert(0,'/tmp'); sys.path.insert(0,'/tmp/sd')
from term import *
import sdmodel, fatimg
from sdmodel import SD
from fatimg import make_fs, read_files
kern=open('/tmp/rel2/camelforth_8000_v1.03.bin','rb').read()
ext1=open('/home/claude/vcf_8031_enhanced/rom/camelforth_ext_a000_v1.01.bin','rb').read()
ext2=open('/tmp/rel2/camelforth_ext2_c000_v1.01.bin','rb').read()
basic=open('/home/claude/vcf_8031_enhanced/rom/basic52_c000_v1.03.bin','rb').read()
ok=True
def chk(c_,m):
    global ok; print(('OK  ' if c_ else 'FALHOU ')+m,flush=True); ok&=bool(c_)
t=T(); t.run(6_000_000,4_000_000); t.out()
t.c.inject(b' ',9600); t.run(500000,200000); t.out(); t.c.fast_tx=True
for cmd,data in (('L 8000',kern),('L A000',ext1),('L C000',basic),('L C000',ext2)):
    r=t.xmodem(data,cmd); print(cmd,repr(r)[:80])
chk(bytes(t.b.ee[0:len(kern)])==kern,'kernel gravado em 8000 pelo monitor')
chk(bytes(t.b.ee[0x2000:0x2000+len(ext1)])==ext1,'extensao 1 em A000')
chk(bytes(t.b.ee[0x4000:0x4000+len(ext2)])==ext2,'extensao 2 em C000 (por cima do BASIC)')
ee={0x8000+i:v for i,v in enumerate(t.b.ee)}
t2=T(ee); t2.run(8_000_000,4_000_000); t2.out(); t2.c.inject(b' ',9600); t2.run(2_000_000,800000); t2.out(); t2.c.fast_tx=False
print(repr(t2.send('B 8000\r',6_000_000))[-120:])
img=make_fs(kind=16,spc=4,files={'LEIA.TXT':b'oi'})
t2.c.sd=SD(img,sdhc=True)
def S(cmd,q=3_000_000,maxs=200):
    for ch in (cmd+'\r').encode():
        t2.c.inject(bytes([ch]),9600); t2.c.run(12000)
    last=-1; quiet=0
    for _ in range(maxs):
        t2.run(4_000_000,2_000_000); tx=t2.c.text()
        quiet=quiet+1 if len(tx)==last else 0; last=len(tx)
        if tx[t2.pos:].endswith('ok\r\n') and quiet>=1: break
        if quiet>=10: break
    o=t2.out(); print('>>',cmd,repr(o[-100:]),flush=True); return o
for i in range(30): t2.c.b.sram[0x3000+i]=65+i%26
chk('ok' in S('1 2 + .'),'Forth sobe com as duas extensoes')
S('SDINIT'); o=S('12288 30 SAVE TESTE.TXT'); chk(read_files(img).get('TESTE.TXT')==bytes(65+i%26 for i in range(30)),'SAVE depois de carregar tudo pelo monitor')
o=S('FILES'); chk('TESTE.TXT' in o and 'LEIA.TXT' in o,'FILES mostra os dois')
o=S('KILL TESTE.TXT'); chk('TESTE.TXT' not in read_files(img),'KILL')
print('RESULTADO:','PASSOU' if ok else 'FALHOU')
