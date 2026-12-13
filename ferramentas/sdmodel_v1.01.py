# Modelo de cartao SD em modo SPI (mode 0) ligado ao CN1: SCK=P1.2, MOSI=P1.3, MISO=P1.4, CS=P3.3
class SD:
    def __init__(s, img, sdhc=True, init_polls=3):
        s.img=img; s.sdhc=sdhc; s.init_polls=init_polls; s.polls=0
        s.cs=1; s.sck=0; s.mosi=1
        s.inb=0; s.nb=0; s.cur=0xFF; s.bit=0; s.q=[]
        s.cmd=[]; s.mode='cmd'; s.app=False; s.idle=True; s.wbuf=[]; s.waddr=0
        s.log=[]; s.nrd=0; s.nwr=0; s.rd_fail=False
    def miso(s): return (s.cur>>(7-s.bit))&1
    def port3(s,v):
        cs=(v>>3)&1
        if cs==1 and s.cs==0: s.cmd=[]; s.mode='cmd'; s.q=[]; s.cur=0xFF; s.bit=0; s.nb=0
        if cs==0 and s.cs==1: s.bit=0; s.nb=0; s.cur=0xFF
        s.cs=cs
    def port1(s,v):
        sck=(v>>2)&1; mosi=(v>>3)&1
        if s.cs==0:
            if sck and not s.sck:            # subida: amostra MOSI
                s.inb=((s.inb<<1)|mosi)&0xFF; s.nb+=1
            elif (not sck) and s.sck:        # descida: apresenta o proximo bit
                if s.nb==8:
                    s.byte(s.inb); s.nb=0; s.bit=0
                    s.cur=s.q.pop(0) if s.q else 0xFF
                else: s.bit=s.nb
        s.sck=sck; s.mosi=mosi
    def lba(s,arg): return arg if s.sdhc else arg//512
    def byte(s,b):
        if s.mode=='cmd':
            if not s.cmd and (b&0xC0)!=0x40: return
            s.cmd.append(b)
            if len(s.cmd)==6: s.docmd(); s.cmd=[]
        elif s.mode=='wtok':
            if b==0xFE: s.mode='wdata'; s.wbuf=[]
        elif s.mode=='wdata':
            s.wbuf.append(b)
            if len(s.wbuf)==514:
                data=bytes(s.wbuf[:512]); s.img.w(s.waddr,data); s.nwr+=1
                s.log.append(('W',s.waddr)); s.q=[0x05,0x00,0x00,0xFF]; s.mode='cmd'
    def docmd(s):
        c=s.cmd[0]&0x3F; arg=int.from_bytes(bytes(s.cmd[1:5]),'big'); s.log.append(('CMD',c,arg))
        r=[0xFF]
        if c==0: s.idle=True; s.app=False; r+=[0x01]
        elif c==8: r+=[0x01 if s.idle else 0,0,0,1,0xAA]
        elif c==55: s.app=True; r+=[0x01 if s.idle else 0x00]; s.q=r; return
        elif c==41 and s.app:
            s.polls+=1
            if s.polls>s.init_polls: s.idle=False
            r+=[0x01 if s.idle else 0x00]
        elif c==58: r+=[0x00,0xC0 if s.sdhc else 0x80,0xFF,0x80,0x00]
        elif c==16: r+=[0x00]
        elif c==17:
            a=s.lba(arg); s.nrd+=1
            if s.rd_fail: r+=[0x04]
            else: r+=[0x00,0xFF,0xFE]+list(s.img.r(a))+[0x12,0x34]
        elif c==24: s.waddr=s.lba(arg); r+=[0x00]; s.mode='wtok'
        else: r+=[0x04]
        s.app=False if c!=55 else s.app
        s.q=r
