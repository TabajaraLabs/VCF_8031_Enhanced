import sys; sys.path.insert(0,'/tmp'); sys.path.insert(0,'/tmp/sd')
from emu51 import *; from fatimg import *; from sdmodel import SD
def prog(n,tag=b'LINHA'):
    b=bytearray()
    for i in range(n):
        ln=bytes([0x89,0x22])+tag+b' %d'%i+bytes([0x22,0x0D])
        b+=bytes([len(ln)+3,(i+1)>>8,(i+1)&255])+ln
    return bytes(b)+b'\x01'
def run(im,sdhc,op,name,data=None,cyc=80_000_000):
    sd=SD(im,sdhc=sdhc)
    fl=read_ihex('/tmp/sd/h2.hex'); f=bytearray([0xFF]*0x2000)
    for a,v in fl.items(): f[a]=v
    b=Board(flash=bytes(f)); c=CPU(b,ea=1); c.sd=sd
    n=(name.split('.')[0].ljust(8)+(name.split('.')[1] if '.' in name else 'BAS').ljust(3)).encode()
    for i,ch in enumerate(n): b.sram[0x7F78+i]=ch
    b.sram[0x7FF4]=op
    if data is not None:
        for i,v in enumerate(data): b.sram[0x200+i]=v
    while b.sram[0x7FF3]!=0xA5 and c.cyc<cyc: c.run(200000)
    return b.sram[0x7FF0],b.sram[0x7FF1],b.sram[0x7FF2],sd,b,c
def check(im,exp,tag):
    got=read_files(im); ok=(got==exp) and fsck(im)
    print(tag,'OK' if ok else 'FALHOU', '' if ok else ({k:len(v) for k,v in got.items()},{k:len(v) for k,v in exp.items()},fsck(im)))
    return ok
if __name__=='__main__':
    kind,spc,sdhc=int(sys.argv[1]),int(sys.argv[2]),(len(sys.argv)<4)
    tot=40960 if kind==16 else (70000 if spc==1 else 600000)
    im=make_fs(kind=kind,total=tot,spc=spc,files={'LEIAME.TXT':b'x'*1000})
    exp={'LEIAME.TXT':b'x'*1000}
    A=prog(30); B=prog(400,b'GRANDE'); A2=prog(120,b'NOVA')
    for op,nm,d in ((1,'ALFA.BAS',A),(1,'BETA.BAS',B),(1,'ALFA.BAS',A2),(2,'BETA.BAS',None),(1,'GAMA.BAS',A),(2,'NAOTEM.BAS',None)):
        r=run(im,sdhc,op,nm,d)
        print(' op',op,nm,'init/mount/res',r[:3],'maxcl',int.from_bytes(bytes(r[4].sram[0x7FAF:0x7FB3]),'big'))
        if op==1 and r[2]==0: exp[nm]=d
        if op==2 and r[2]==0: exp.pop(nm,None)
        check(im,exp,'   fs apos')
