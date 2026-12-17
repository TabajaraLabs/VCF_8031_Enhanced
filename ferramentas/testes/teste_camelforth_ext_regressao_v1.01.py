import sys; sys.path.insert(0,'/tmp/cfx2')
from harness import *
from i2cmodel import I2C, LCD2
import i2cmodel, sdmodel, fatimg
ee=load('/tmp/cfx/k_new.hex')
ext=open('/home/claude/vcf_8031_enhanced/rom/camelforth_ext_a000_v1.01.bin','rb').read()
for i,b in enumerate(ext): ee[0xA000+i]=b
s=start(ee)
c=s.c
c.i2c=I2C()
print([n for n in dir(i2cmodel) if not n.startswith('_')])
sys.path.insert(0,'/tmp/sd')
from sdmodel import SD
from fatimg import make_fs
ok=True
def chk(c_,msg):
    global ok
    print(('OK  ' if c_ else 'FALHOU ')+msg); ok&=bool(c_)
def L(cmd,q=3_000_000):
    for ch in (cmd+'\r').encode():
        c.inject(bytes([ch]),9600); c.run(12000)
    last=-1
    for _ in range(200):
        s.run(2_000_000,q)
        t=c.text()
        if len(t)==last: break
        last=len(t)
    o=s.out(); print('>>',cmd,'\n  ',repr(o)); return o
c.i2c=I2C(); c.i2c.lcd=i2cmodel.LCD2() if False else c.i2c.lcd
chk('ok' in L('1 2 + .'),'kernel vivo')
o=L('.HORA'); chk('13:45:30' in o,'.HORA')
o=L('4 RTCR .'); chk('25' in o,'RTCR dia')
L('99 6 RTCW'); o=L('6 RTCR .'); chk('99' in o,'RTCW/RTCR ano 99')
chk(('rtcw',6,0x99) in c.i2c.log,'RTCW gravou BCD 99h')
L('0 255 RTCW'); 
o=L('7 RTCR .'); 
L('39 1602 LCDINIT'); L(': T1 S" OLA MUTIRAO" LCDTYPE ; T1'); L('1 3 LCDPOS 65 LCDCHR -123 LCD.')
t=c.i2c.lcd.text(); print(t)
chk(t[0].startswith('OLA MUTIRAO'),'LCD linha 0'); chk(t[1][3]=='A' and '-123' in t[1],'LCD linha 1 (pos + numero)')
L('13 LCDCHR 66 LCDCHR'); t=c.i2c.lcd.text(); chk(t[1][0]=='B' or t[0][0]=='B','CR vai para a linha seguinte')
L('12 LCDCHR'); t=c.i2c.lcd.text(); chk(t[0].strip()=='' ,'FF limpa')
o=L('0 0 LCDINIT'); chk('LCD tipo?' in o,'LCDINIT invalido aborta')
# BEEP
tog=[]; last=[c.sfr[0x30]>>5&1]; orig=c.step
def st():
    orig(); v=c.sfr[0x30]>>5&1
    if v!=last[0]: tog.append(c.cyc); last[0]=v
c.step=st
for f,ms in ((440,200),(1000,100),(4000,50),(100,100)):
    tog.clear(); L('%d %d BEEP'%(f,ms),6_000_000)
    per=[tog[i+2]-tog[i] for i in range(0,len(tog)-2,2)]
    fr=11059200/12/(sum(per)/len(per)); dur=(tog[-1]-tog[0])*12/11059200*1000
    print('f=%d medido %.1f Hz  dur %.1f ms  toggles %d final %d'%(f,fr,dur,len(tog),last[0]))
    chk(abs(fr/f-1)<0.04 and abs(dur/ms-1)<0.06 and last[0]==0,'BEEP %d Hz %d ms'%(f,ms))
c.step=orig
o=L('30 100 BEEP'); chk('BEEP?' in o,'BEEP fora da faixa aborta')
# SD
img=make_fs(kind=16,files={'T.FS':b': SQ DUP * ;\r\n7 SQ .\r\n','LEIA.TXT':b'x'*1500})
c.sd=SD(img,sdhc=True)
o=L('SDINIT',6_000_000); chk('SD ' not in o,'SDINIT')
chk(c.sd.log and c.sd.log[0][:2]==('CMD',0),'CMD0 enviado')
L('0 0 28672 SDREAD'); chk(bytes(img.r(0))==bytes(c.b.sram[0x7000:0x7200]),'SDREAD setor 0')
o=L('FILES',8_000_000); chk('T.FS' in o and 'LEIA.TXT' in o and '1500' in o,'FILES')
o=L('SLOAD T.FS',8_000_000); chk('49' in o,'SLOAD executou o arquivo (7 SQ . = 49)')
o=L('SQ 5 SWAP DROP . 9 SQ .'); chk('81' in o,'palavra do arquivo ficou no dicionario')
o=L('SLOAD NADA.FS'); chk('sem arquivo' in o,'arquivo inexistente')
for i in range(512): c.b.sram[0x7000+i]=i&255
L('5 0 28672 SDWRITE'); chk(bytes(img.r(5))==bytes(c.b.sram[0x7000:0x7200]),'SDWRITE')
# SDSC
img2=make_fs(kind=32,spc=8,total=70000,files={'A.FS':b'1 2 + .\n'})
c.sd=SD(img2,sdhc=False)
L('SDINIT',6_000_000)
o=L('FILES',8_000_000); chk('A.FS' in o,'FAT32 SDSC FILES')
o=L('SLOAD A.FS',8_000_000); chk('3' in o,'FAT32 SDSC SLOAD')
open('/tmp/cfx/CMT.FS','w')
img3=make_fs(kind=16,files={'C.FS':b'\\ comentario\r\n( outro ) : DOBRO 2 * ;\r\n21 DOBRO .\r\n'})
c.sd=SD(img3,sdhc=True); L('SDINIT',6_000_000)
o=L('SLOAD C.FS',8_000_000); chk('42' in o,'SLOAD com comentarios \\ e ( )')
print('RESULTADO:','PASSOU' if ok else 'FALHOU')
