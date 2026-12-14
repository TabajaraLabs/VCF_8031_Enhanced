class I2C:
    """barramento I2C no P1.0 (SDA) e P1.1 (SCL) com um RTC DS1307 (68h) e um LCD PCF8574 (27h)"""
    def __init__(s):
        s.sda_m=1; s.scl=1; s.slave_sda=1
        s.state='idle'; s.bits=0; s.nb=0; s.addr=None; s.rw=0; s.log=[]
        s.regs=bytearray(64); s.ptr=0; s.first=True
        s.regs[0:7]=bytes([0x30,0x45,0x13,0x04,0x25,0x12,0x26])   # 13:45:30, dow 4, 25/12/26
        s.pcf_bytes=[]; s.lcd=LCD()
        s.rdbyte=None
    def sda_line(s): return s.sda_m & s.slave_sda
    def write(s,sda,scl):
        old_sda=s.sda_line(); old_scl=s.scl
        s.sda_m=sda; s.scl=scl
        new_sda=s.sda_line()
        if scl and old_scl:
            if old_sda and not new_sda: s.on_start()
            elif not old_sda and new_sda: s.on_stop()
        if scl and not old_scl: s.on_rise()
        if not scl and old_scl: s.on_fall()
    def on_start(s):
        s.state='addr'; s.nb=0; s.bits=0; s.slave_sda=1; s.first=True
    def on_stop(s):
        s.state='idle'; s.slave_sda=1
    def on_rise(s):
        if s.state in('addr','wdata'):
            if s.nb<8:
                s.bits=((s.bits<<1)|s.sda_line())&0xFF; s.nb+=1
        elif s.state=='rdata':
            pass
        if s.state=='rack': s.ack_master=s.sda_line()
    def on_fall(s):
        if s.state=='addr' and s.nb==8:
            a=s.bits>>1; s.rw=s.bits&1
            if a in (0x68,0x27):
                s.addr=a; s.slave_sda=0; s.state='ack_addr'
            else: s.state='idle'
        elif s.state=='ack_addr':
            s.slave_sda=1
            if s.rw: s.load_read(); s.state='rdata'
            else: s.state='wdata'; s.nb=0; s.bits=0
        elif s.state=='wdata' and s.nb==8:
            b=s.bits; s.nb=0; s.bits=0; s.slave_sda=0; s.state='ack_w'; s.wbyte=b
            s.got(b)
        elif s.state=='ack_w':
            s.slave_sda=1; s.state='wdata'
        elif s.state=='rdata':
            # apresenta o proximo bit
            if s.nb<8:
                s.slave_sda=(s.rdbyte>>(7-s.nb))&1; s.nb+=1
            else:
                s.slave_sda=1; s.state='rack'
        elif s.state=='rack':
            if s.ack_master==0: s.load_read(); s.state='rdata'
            else: s.slave_sda=1; s.state='idle'
        if s.state=='rack_chk': pass
    def load_read(s):
        s.rdbyte=s.regs[s.ptr&63] if s.addr==0x68 else 0xFF
        if s.addr==0x68: s.ptr+=1
        s.nb=0; s.slave_sda=(s.rdbyte>>7)&1; s.nb=1
    def got(s,b):
        if s.addr==0x68:
            if s.first: s.ptr=b&63; s.first=False
            else: s.regs[s.ptr&63]=b; s.ptr+=1; s.log.append(('rtcw',s.ptr-1,b))
        else:
            s.pcf_bytes.append(b); s.lcd.pcf(b)
class LCD:
    def __init__(s):
        s.nib=[]; s.last=0; s.ddr=0; s.mem={}; s.cmds=[]; s.bits4=False; s.init=0
    def pcf(s,b):
        e=(b>>2)&1; le=(s.last>>2)&1
        if le and not e:   # E 1->0 : captura
            n=(b>>4)&15
            if not s.bits4:
                if n==2: s.bits4=True
                s.last=b; return
            s.nib.append((n,b&1))
            if len(s.nib)==2:
                (h,rs),(l,_)=s.nib; s.nib=[]; v=(h<<4)|l; s.byte(v,rs)
        s.last=b
    def byte(s,v,rs):
        if rs:
            s.mem[s.ddr]=chr(v); s.ddr+=1
        else:
            s.cmds.append(v)
            if v==1: s.mem={}; s.ddr=0
            elif v&0x80: s.ddr=v&0x7F
    def text(s,cols=16,rows=2):
        base=[0x00,0x40,0x14,0x54]
        return [''.join(s.mem.get(base[r]+c,' ') for c in range(cols)) for r in range(rows)]


class LCD2:
    """LCD 40x4: dois HD44780; E no bit 2 e E2 no bit 1 (RW) do PCF8574"""
    def __init__(s): s.c=[LCD(),LCD()]
    def pcf(s,b):
        s.c[0].pcf(b & ~2)
        s.c[1].pcf((b & ~6) | (4 if b&2 else 0))
    def text(s,cols=40):
        a=s.c[0].text(cols,2); d=s.c[1].text(cols,2); return a+d
