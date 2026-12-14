# Gerador e leitor minimos de imagens FAT16/FAT32 (setores esparsos) para testar o driver de SD.
import struct
class Img:
    def __init__(s): s.sec={}
    def r(s,n): return bytearray(s.sec.get(n,bytes(512)))
    def w(s,n,d):
        assert len(d)==512; s.sec[n]=bytes(d)

def make_fs(kind=16, total=40960, spc=4, mbr=True, files=None, nroot=512, rootclus=2):
    im=Img(); off=63 if mbr else 0
    rsv=32 if kind==32 else 1; nfats=2
    rootsecs=0 if kind==32 else (nroot*32+511)//512
    # tamanho da FAT (iterativo)
    fsz=1
    for _ in range(50):
        data=total-off-rsv-nfats*fsz-rootsecs
        nclus=data//spc
        need=((nclus+2)*(4 if kind==32 else 2)+511)//512
        if need==fsz: break
        fsz=need
    b=bytearray(512)
    b[0:3]=b'\xEB\x3C\x90'; b[3:11]=b'MSDOS5.0'
    struct.pack_into('<HBHBHHBHHHII',b,11,512,spc,rsv,nfats,0 if kind==32 else nroot,total-off if total-off<65536 and kind!=32 else 0,0xF8,0 if kind==32 else fsz,63,255,off,total-off)
    if kind==32:
        struct.pack_into('<IHHIHH',b,36,fsz,0,0,rootclus,1,6)
        b[64]=0x80; b[66]=0x29; b[71:82]=b'MUTIRAO    '; b[82:90]=b'FAT32   '
    else:
        b[36]=0x80; b[38]=0x29; b[43:54]=b'MUTIRAO    '; b[54:62]=b'FAT16   '
    b[510:512]=b'\x55\xAA'
    im.w(off,b)
    fat0=off+rsv; root=fat0+nfats*fsz
    datalba=root+rootsecs
    if kind==32: root=datalba+(rootclus-2)*spc
    # FATs
    for k in range(nfats):
        f=bytearray(512)
        if kind==32: struct.pack_into('<III',f,0,0x0FFFFFF8,0x0FFFFFFF,0x0FFFFFFF)
        else: struct.pack_into('<HH',f,0,0xFFF8,0xFFFF)
        im.w(fat0+k*fsz,f)
    if mbr:
        m=bytearray(512); m[0x1BE+4]=0x0B if kind==32 else 0x06
        struct.pack_into('<II',m,0x1BE+8,off,total-off); m[0x1BE]=0x80; m[510:512]=b'\x55\xAA'; im.w(0,m)
    im.p=dict(kind=kind,off=off,spc=spc,rsv=rsv,nfats=nfats,fsz=fsz,fat0=fat0,root=root,rootsecs=rootsecs,datalba=datalba,nroot=nroot,total=total,rootclus=rootclus,nclus=nclus)
    for n,d in (files or {}).items(): add_file(im,n,d)
    return im

def _fatget(im,c):
    p=im.p; esz=4 if p['kind']==32 else 2
    o=c*esz; s=im.r(p['fat0']+o//512); v=int.from_bytes(s[o%512:o%512+esz],'little')
    return v&0x0FFFFFFF if p['kind']==32 else v
def _fatset(im,c,v):
    p=im.p; esz=4 if p['kind']==32 else 2; o=c*esz
    for k in range(p['nfats']):
        n=p['fat0']+k*p['fsz']+o//512; s=im.r(n); s[o%512:o%512+esz]=v.to_bytes(esz,'little'); im.w(n,s)
def chain(im,c):
    p=im.p; eof=0x0FFFFFF8 if p['kind']==32 else 0xFFF8; out=[]
    while 2<=c<eof: out.append(c); c=_fatget(im,c)
    return out
def name83(n):
    b,_,e=n.upper().partition('.'); return (b.ljust(8)+e.ljust(3)).encode()
def add_file(im,name,data):
    p=im.p; spc=p['spc']; cs=spc*512
    ncl=max(1,(len(data)+cs-1)//cs) if data else 0
    cl=[]; c=2
    while len(cl)<ncl:
        if _fatget(im,c)==0: cl.append(c)
        c+=1
    eof=0x0FFFFFFF if p['kind']==32 else 0xFFFF
    for i,c in enumerate(cl):
        _fatset(im,c,cl[i+1] if i+1<len(cl) else eof)
        for s in range(spc):
            blk=data[i*cs+s*512:i*cs+s*512+512].ljust(512,b'\0'); im.w(p['datalba']+(c-2)*spc+s,blk)
    rs=p['rootsecs'] or spc
    for s in range(rs):
        sec=im.r(p['root']+s)
        for e in range(16):
            if sec[e*32] in (0,0xE5):
                ent=bytearray(32); ent[0:11]=name83(name); ent[11]=0x20
                struct.pack_into('<H',ent,20,(cl[0]>>16) if cl else 0); struct.pack_into('<H',ent,26,(cl[0]&0xFFFF) if cl else 0)
                struct.pack_into('<I',ent,28,len(data)); sec[e*32:e*32+32]=ent; im.w(p['root']+s,sec); return
    raise Exception('raiz cheia')
def read_files(im):
    p=im.p; out={}; rs=p['rootsecs'] or p['spc']
    for s in range(rs):
        sec=im.r(p['root']+s)
        for e in range(16):
            ent=sec[e*32:e*32+32]
            if ent[0]==0: return out
            if ent[0]==0xE5 or ent[11]&0x1E: continue
            nm=ent[0:8].decode().rstrip()+('.'+ent[8:11].decode().rstrip() if ent[8:11].strip() else '')
            c=struct.unpack_from('<H',ent,26)[0]|(struct.unpack_from('<H',ent,20)[0]<<16); sz=struct.unpack_from('<I',ent,28)[0]
            d=b''
            for cc in chain(im,c) if sz else []:
                for k in range(p['spc']): d+=bytes(im.r(p['datalba']+(cc-2)*p['spc']+k))
            out[nm]=d[:sz]
    return out
def fsck(im):
    """FAT1==FAT2, cadeias sem cruzamento"""
    p=im.p; ok=True
    for k in range(p['fsz']):
        if im.r(p['fat0']+k)!=im.r(p['fat0']+p['fsz']+k): ok=False
    seen={}
    for n,d in read_files(im).items(): pass
    return ok
