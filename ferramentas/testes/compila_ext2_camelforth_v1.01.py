import sys; sys.path.insert(0,'/tmp/cfx2')
from harness import *
import re
ee=load('/tmp/cfx/k_new.hex')
e1=open('/home/claude/vcf_8031_enhanced/rom/camelforth_ext_a000_v1.01.bin','rb').read()
for i,b in enumerate(e1): ee[0xA000+i]=b
HDR=9
lat=e1[5]|(e1[6]<<8); dp=e1[7]|(e1[8]<<8)
hdr=[0x02,0,0,0x46,0x58,lat&255,lat>>8,dp&255,dp>>8]
for i,b in enumerate(hdr): ee[0xC000+i]=b
s=start(ee)
print(s.out())
def sendline(l):
    for ch in (l+'\r').encode():
        s.c.inject(bytes([ch]),9600); s.c.run(12000)
    last=-1
    for _ in range(60):
        s.run(400000,300000)
        t=s.c.text()
        if len(t)==last and t.endswith('\n'): break
        last=len(t)
    return s.out()
print(repr(sendline('HEX %X IDP ! DECIMAL'%(0xC000+HDR))))
srcf=sys.argv[1] if len(sys.argv)>1 else '/tmp/cfx/ext2.fs'
src=[l.rstrip() for l in open(srcf) if l.strip() and not l.lstrip().startswith('\\')]
bad=0
for i,l in enumerate(src):
    if len(l)>78: print('LINHA LONGA',i,l)
    o=sendline(l); print(i,repr(o[-40:]),flush=True)
    if re.search(r'\?\s*$',o) and 'ok' not in o[-6:]:
        print('LINHA',i,l,'->',repr(o)); bad+=1
        if bad>8: break
print('erros',bad)
def rd(a): return s.b.sram[0x7B00+a]|(s.b.sram[0x7B00+a+1]<<8)
latest=rd(14); dpn=rd(8); idp=rd(20)
print('LATEST %04X DP %04X IDP %04X'%(latest,dpn,idp))
img=bytearray(s.b.ee[0x4000:idp-0x8000])
img[5]=latest&255; img[6]=latest>>8; img[7]=dpn&255; img[8]=dpn>>8
open('/tmp/cfx2/ext_c000.bin','wb').write(img)
print('extensao 2: %d bytes (C000-%04X)'%(len(img),idp-1))

from verif import verif
sys.exit(1 if verif('/tmp/cfx2/ext_c000.bin',0xC000,latest) else 0)
