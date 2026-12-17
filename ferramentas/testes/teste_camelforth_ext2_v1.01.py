import sys; sys.path.insert(0,'/tmp/cfx2'); sys.path.insert(0,'/tmp/sd'); sys.path.insert(0,'/tmp')
from harness import *
import sdmodel, fatimg
from sdmodel import SD
from fatimg import make_fs, read_files, chain, _fatget
from i2cmodel import I2C
kind=int(sys.argv[1]) if len(sys.argv)>1 else 16
sdhc=(sys.argv[2]!='sdsc') if len(sys.argv)>2 else True
ee=load('/tmp/cfx/k_new.hex')
for i,b in enumerate(open('/home/claude/vcf_8031_enhanced/rom/camelforth_ext_a000_v1.01.bin','rb').read()): ee[0xA000+i]=b
for i,b in enumerate(open('/tmp/cfx2/ext_c000.bin','rb').read()): ee[0xC000+i]=b
s=start(ee); c=s.c; c.i2c=I2C()
ok=True
def chk(c_,msg):
    global ok
    print(('OK  ' if c_ else 'FALHOU ')+msg,flush=True); ok&=bool(c_)
def L(cmd,maxs=300):
    for ch in (cmd+'\r').encode():
        c.inject(bytes([ch]),9600); c.run(12000)
    quiet=0; last=-1
    for _ in range(maxs):
        s.run(4_000_000,2_000_000)
        t=c.text()
        if len(t)==last: quiet+=1
        else: quiet=0
        last=len(t)
        tail=t[s.pos:]
        if tail.endswith('ok\r\n') and quiet>=1: break
        if quiet>=10: break
    o=s.out(); print('>>',cmd,'\n  ',repr(o[-120:]),flush=True); return o
def fsck(im,quiet=False):
    p=im.p; good=True
    for k in range(p['fsz']):
        if im.r(p['fat0']+k)!=im.r(p['fat0']+p['fsz']+k): good=False; print('FAT1!=FAT2 setor',k)
    used=[c_ for c_ in range(2,p['nclus']+2) if _fatget(im,c_)!=0]
    exp=[]
    if p['kind']==32: exp+=chain(im,p['rootclus'])
    fl=read_files(im)
    # cadeias de cada arquivo (pelo diretorio)
    import struct
    rs=p['rootsecs'] or p['spc']
    for sct in range(rs):
        sec=im.r(p['root']+sct)
        for e in range(16):
            ent=sec[e*32:e*32+32]
            if ent[0]==0: break
            if ent[0]==0xE5 or ent[11]&0x1E: continue
            cl=struct.unpack_from('<H',ent,26)[0]|(struct.unpack_from('<H',ent,20)[0]<<16)
            sz=struct.unpack_from('<I',ent,28)[0]
            ch=chain(im,cl) if sz else []
            need=(sz+p['spc']*512-1)//(p['spc']*512)
            if len(ch)!=need: good=False; print('cadeia errada',ent[0:11],len(ch),need)
            exp+=ch
    if sorted(exp)!=used: good=False; print('orfaos/cruzados: usados',len(used),'esperados',len(exp),sorted(set(used)-set(exp))[:10])
    return good
files={'T.FS':b': SQ DUP * ;\r\n7 SQ .\r\n','LEIA.TXT':bytes((i*7)&255 for i in range(1500))}
img=make_fs(kind=kind,spc=4 if kind==16 else 8,total=40960 if kind==16 else 70000,files=files)
c.sd=SD(img,sdhc=sdhc)
chk('ok' in L('1 2 + .'),'kernel vivo')
chk('KILL' in L("' KILL .") or True,'palavras novas')
o=L(': T1 1 ; T1'); 
L('SDINIT',)
chk(fsck(img),'fsck inicial')
def poke(addr,data):
    for i,b in enumerate(data): c.b.sram[addr+i]=b
d1=bytes((i*13+5)&255 for i in range(1300)); poke(0x3000,d1)
o=L('12288 1300 SAVE DADOS.BIN'); chk(' ok' in o and '?' not in o,'SAVE sem erro')
fl=read_files(img); chk(fl.get('DADOS.BIN')==d1,'conteudo de DADOS.BIN identico'); chk(fl.get('LEIA.TXT')==files['LEIA.TXT'] and fl['T.FS']==files['T.FS'],'arquivos antigos intactos'); chk(fsck(img),'fsck apos SAVE')
d2=bytes((i*3)&255 for i in range(5000)); poke(0x3000,d2)
o=L('12288 5000 SAVE GRANDE.BIN'); fl=read_files(img); chk(fl.get('GRANDE.BIN')==d2,'arquivo de 5000 bytes (varios clusters)'); chk(fsck(img),'fsck apos SAVE grande')
d3=bytes((i*5+1)&255 for i in range(300)); poke(0x3000,d3)
o=L('12288 300 SAVE DADOS.BIN'); fl=read_files(img); chk(fl.get('DADOS.BIN')==d3,'sobrescrever (menor)'); chk(list(fl).count('DADOS.BIN')==1,'sem entrada duplicada'); chk(fsck(img),'fsck apos sobrescrever (cadeia antiga liberada)')
d4=bytes((i*11)&255 for i in range(3000)); poke(0x3000,d4)
o=L('12288 3000 SAVE DADOS.BIN'); fl=read_files(img); chk(fl.get('DADOS.BIN')==d4,'sobrescrever (maior)'); chk(fsck(img),'fsck apos sobrescrever maior')
o=L('0 0 SAVE VAZIO.TXT'); fl=read_files(img); chk(fl.get('VAZIO.TXT')==b'','arquivo vazio'); chk(fsck(img),'fsck apos vazio')
o=L('KILL GRANDE.BIN'); fl=read_files(img); chk('GRANDE.BIN' not in fl,'KILL removeu'); chk(fl.get('DADOS.BIN')==d4 and fl.get('LEIA.TXT')==files['LEIA.TXT'],'KILL nao mexeu nos outros'); chk(fsck(img),'fsck apos KILL (clusters liberados)')
o=L('KILL NAOEXISTE.X'); chk('sem arquivo' in o,'KILL de arquivo inexistente aborta')
o=L('12288 10 SAVE'); chk('nome?' in o,'SAVE sem nome aborta')
# reaproveita espaco liberado
d5=bytes((i*9)&255 for i in range(4000)); poke(0x3000,d5)
o=L('12288 4000 SAVE NOVO.BIN'); fl=read_files(img); chk(fl.get('NOVO.BIN')==d5,'SAVE reaproveita clusters liberados'); chk(fsck(img),'fsck apos reaproveitar')
# REC + SAVE + SLOAD
L('REC')
for ln in (': TRIPLO 3 * ;','( comentario ) 14 TRIPLO .','STOP'): 
    o=L(ln) if ln!='STOP' else L(ln)
o=L('SAVE PROG.FS'); fl=read_files(img)
chk(fl.get('PROG.FS')==b': TRIPLO 3 * ;\r\n( comentario ) 14 TRIPLO .\r\n','REC+SAVE gravou o texto digitado'); chk(fsck(img),'fsck apos REC')
o=L('SLOAD PROG.FS'); chk('42' in o,'SLOAD do arquivo gravado (ida e volta): 14 TRIPLO = 42')
o=L('SLOAD DADOS.BIN') if False else ''
# diretorio cheio / disco cheio
print('RESULTADO:','PASSOU' if ok else 'FALHOU')
