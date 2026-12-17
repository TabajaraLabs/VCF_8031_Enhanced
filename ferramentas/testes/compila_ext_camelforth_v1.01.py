import sys; sys.path.insert(0,'/tmp/cfx')
from harness_camelforth_v1.01 import *
import subprocess,re
subprocess.run('python3 /tmp/cfx/conv.py >/dev/null; python3 /tmp/cfx/build.py',shell=True,cwd='/tmp/cfx')
ee=load('/tmp/cfx/full.hex')
lst=open('/tmp/cfx/full.lst').read()
link=int(re.search(r'^LINK\s+SET\s+([0-9A-F]+)',lst,re.M).group(1),16)
end=max(a for a in ee if a<0xB800)+1
print('asm termina em %04X link=%04X'%(end,link))
# cabecalho provisorio
ee[0xA005]=link&255; ee[0xA006]=link>>8; ee[0xA007]=0x00; ee[0xA008]=0x60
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
print(repr(sendline('HEX %X IDP ! DECIMAL'%end)))
src=[l.rstrip() for l in open('/tmp/cfx/ext.fs') if l.strip() and not l.lstrip().startswith('\\')]
bad=0
for i,l in enumerate(src):
    o=sendline(l); print(i,repr(o[-40:]),flush=True)
    if re.search(r'\?\s*$',o):
        print('LINHA',i,l,'->',repr(o)); bad+=1
        if bad>8: break
print('erros',bad)
def rd(a):  # le U+off
    return s.b.sram[0x7B00+a]|(s.b.sram[0x7B00+a+1]<<8)
latest=rd(14); dp=rd(8); idp=rd(20)
print('IDP %04X'%idp)
print('LATEST %04X DP %04X IDP %04X'%(latest,dp,idp))
img=bytes(s.b.ee[0x2000:idp-0x8000])
img=bytearray(img); img[5]=latest&255; img[6]=latest>>8; img[7]=dp&255; img[8]=dp>>8
open('/tmp/cfx/ext_a000.bin','wb').write(img)
print('extensao: %d bytes (A000-%04X)'%(len(img),idp-1))
