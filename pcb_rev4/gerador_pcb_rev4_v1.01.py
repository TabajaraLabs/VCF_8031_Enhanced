import sys; sys.path.insert(0,'/tmp/ger')
from pins import pinpos
import uuid
YF=80.0
def K(x,y): return (round(x,3),round(YF-y,3))
nets={}
def N(n):
    return nets.setdefault(n,len(nets)+1)
N('')
fps=[]; texts=[]; holes=[]
def pad(num,x,y,net,drill=0.95,size=1.7,shape='circle',sq=False):
    return dict(num=str(num),x=x,y=y,net=net,drill=drill,size=size,shape='rect' if sq else shape)
def fp(ref,val,pads,desc=''):
    fps.append(dict(ref=ref,val=val,pads=pads))
def sig(d,chip,N_):
    p=[]
    for n in range(1,N_+1):
        x,y=pinpos(chip,n); p.append(pad(n,x,y,d.get(n,''),sq=(n==1),shape='circle'))
    return p
u1={1:'I/O0',2:'I/O1',3:'I/O2',4:'I/O3',5:'I/O4',6:'I/O5',7:'I/O6',8:'I/O7',9:'RESET',10:'RXD',11:'TXD',12:'INT0',13:'I/OINT',14:'T0',15:'T1',16:'/WRITE',17:'/READ',18:'XTAL2',19:'XTAL1',20:'GND',21:'A8',22:'A9',23:'A10',24:'A11',25:'A12',26:'A13',27:'A14',28:'A15',29:'/PSEN',30:'ALE',31:'+5V',32:'AD7',33:'AD6',34:'AD5',35:'AD4',36:'AD3',37:'AD2',38:'AD1',39:'AD0',40:'+5V'}
u2={1:'GND',2:'AD0',3:'AD1',4:'AD2',5:'AD3',6:'AD4',7:'AD5',8:'AD6',9:'AD7',10:'GND',11:'ALE',12:'A7',13:'A6',14:'A5',15:'A4',16:'A3',17:'A2',18:'A1',19:'A0',20:'+5V'}
u3={1:'A13',2:'A14',3:'A15',4:'GND',5:'GND',6:'+5V',7:'E000',8:'GND',9:'C000',10:'A000',11:'8000',12:'6000',13:'4000',14:'2000',15:'0000',16:'+5V'}
# U4 = X28C256 no soquete da 2764
u4={1:'A14',2:'A12',3:'A7',4:'A6',5:'A5',6:'A4',7:'A3',8:'A2',9:'A1',10:'A0',11:'AD0',12:'AD1',13:'AD2',14:'GND',15:'AD3',16:'AD4',17:'AD5',18:'AD6',19:'AD7',20:'/CE_EEPROM',21:'A10',22:'/OE_MEM',23:'A11',24:'A9',25:'A8',26:'A13',27:'/WRITE',28:'+5V'}
u5={1:'/PSEN',2:'/PSEN',3:'N_U5_1Y',4:'A15',5:'A15',6:'/CE_EEPROM',7:'GND',8:'N_U5_3Y',9:'/PSEN',10:'/READ',11:'/OE_MEM',12:'N_U5_3Y',13:'N_U5_3Y',14:'+5V'}
u6={1:'A14',2:'A12',3:'A7',4:'A6',5:'A5',6:'A4',7:'A3',8:'A2',9:'A1',10:'A0',11:'AD0',12:'AD1',13:'AD2',14:'GND',15:'AD3',16:'AD4',17:'AD5',18:'AD6',19:'AD7',20:'A15',21:'A10',22:'/OE_MEM',23:'A11',24:'A9',25:'A8',26:'A13',27:'/WRITE',28:'+5V'}
for ref,val,d,n in (('U1','AT89S52',u1,40),('U2','74HCT573',u2,20),('U3','74HCT138',u3,16),('U4','X28C256',u4,28),('U5','74HCT00',u5,14),('U6','62256',u6,28)):
    fp(ref,val,sig(d,ref,n))
# CN1 2x10 ; pino1 em y=64.77
def hdr2(ref,val,x0,ncol,odd,even):
    p=[]
    for k in range(ncol):
        p.append(pad(2*k+1,x0+2.54*k,64.77,odd.get(2*k+1,''),sq=(k==0)))
        p.append(pad(2*k+2,x0+2.54*k,67.31,even.get(2*k+2,'')))
    fp(ref,val,p)
cn1={1:'I/O0',3:'I/O1',5:'I/O2',7:'I/O3',9:'I/O4',11:'I/O5',13:'I/O6',15:'I/O7',17:'I/OINT',19:'T0',2:'+5V',4:'+5V',6:'',8:'GND',10:'GND',12:'GND',14:'GND',16:'GND',18:'GND',20:'T1'}
hdr2('CN1','CONECTOR 2x10',16.637,10,cn1,cn1)
names=['INT0','2000','4000','6000','8000','A000','C000','E000','GND','AD7','AD6','AD5','AD4','AD3','AD2','AD1','AD0','RESET','ALE','/PSEN']
cn2={}
odd=['INT0','2000','4000','6000','8000','A000','C000','E000','GND','AD7','AD6','AD5','AD4','AD3','AD2','AD1','AD0','RESET','ALE','/PSEN']
ev=['A15','A14','A13','A12','A11','A10','A9','A8','GND','A7','A6','A5','A4','A3','A2','A1','A0','+5V','/READ','/WRITE']
for k in range(20): cn2[2*k+1]=odd[k]; cn2[2*k+2]=ev[k]
hdr2('CN2','CONECTOR 2x20',54.74,20,cn2,cn2)
fp('CN3','SERIAL',[pad(i+1,-2.032,61.85-2.54*i,['+5V','+3V3','RXD','TXD','GND'][i],sq=(i==0)) for i in range(5)])
def two(ref,val,a,b,na,nb): fp(ref,val,[pad(1,a[0],a[1],na,sq=False),pad(2,b[0],b[1],nb)])
two('C1','100nF',(21.72,55.88),(26.8,55.88),'+5V','GND')
two('C2','100nF',(38.23,55.88),(43.31,55.88),'+5V','GND')
two('C3','100nF',(38.23,25.4),(43.31,25.4),'+5V','GND')
two('C4','100nF',(50.93,55.88),(56.01,55.88),'+5V','GND')
two('C5','100nF',(69.98,55.88),(75.06,55.88),'+5V','GND')
two('C6','100nF',(92.84,55.88),(97.92,55.88),'+5V','GND')
two('C7','33pF',(2.67,5.08),(7.75,5.08),'GND','XTAL1')
two('C8','33pF',(2.67,10.16),(7.75,10.16),'GND','XTAL2')
two('X1','11,0592MHz',(11.56,5.08),(11.56,10.16),'XTAL1','XTAL2')
two('C13','4,7uF',(9.02,46.99),(9.02,49.53),'RESET','GND')
two('R1','82k',(6.99,29.11),(6.99,16.61),'+5V','RESET')
two('D1','1N4148',(11.43,29.14),(11.43,16.64),'RESET','+5V')
two('C9','100nF',(71.88,3.81),(76.96,3.81),'+5V','GND')
two('C10','100nF',(63.5,3.81),(68.58,3.81),'+5V','GND')
two('C11','10uF',(73.15,10.16),(75.69,10.16),'+5V','GND')
two('C12','10uF',(64.77,10.16),(67.31,10.16),'VIN','GND')
two('R2','180R',(85.19,15.49),(97.69,15.49),'+5V','N_LED')
two('D2','LED',(53.71,20.06),(55.51,21.85),'N_LED','GND')
fp('SW1','RESET',[pad(1,7.02,34.34,'RESET'),pad(2,11.52,34.34,'GND'),pad(3,7.02,40.84,'RESET'),pad(4,11.52,40.84,'GND')])
fp('U7','7805',[pad(1,80.14,10.16,'VIN',sq=True),pad(2,80.14,7.62,'GND'),pad(3,80.14,5.08,'+5V')])
fp('CN4','ENTRADA DC',[pad(1,56.13,14.0,'VIN',drill=2.6,size=4),pad(2,56.13,8.0,'GND',drill=2.6,size=4),pad(3,60.83,11.0,'GND',drill=2.6,size=4)])
# NOVOS opcionais (rev4)
fp('JP1','I2C',[pad(i+1,88.0+2.54*i,10.16,['GND','+5V','I/O0','I/O1'][i],sq=(i==0)) for i in range(4)])
fp('JP2','SD',[pad(i+1,88.0+2.54*i,12.7,['GND','+5V','I/O2','I/O3','I/O4','I/OINT'][i],sq=(i==0)) for i in range(6)])
fp('Q1','BC547',[pad(1,88.0,6.35,'GND',sq=True),pad(2,90.54,6.35,'N_BASE'),pad(3,93.08,6.35,'N_BUZ')])
two('R3','1k',(88.0,3.18),(93.08,3.18),'T1','N_BASE')
two('D3','1N4148',(95.62,3.18),(95.62,6.35),'+5V','N_BUZ')
fp('BZ1','BUZZER',[pad(1,50.0,28.0,'+5V',sq=True),pad(2,52.54,28.0,'N_BUZ')])
# furos de fixação
for x,y in ((-2,3),(109,3)): holes.append((x,y,3.25))
TOP=77.0
for x,y in ((-2,TOP-3),(109,TOP-3)): holes.append((x,y,3.25))
# textos (PT-BR)
def T(s,x,y,size=1.0,rot=0,layer='F.SilkS'): texts.append((s,x,y,size,rot,layer))
T('COMPUTADOR 8031 PARA O VCFSW',-4.2,10,1.3,90)
for ref,(x,y) in {'C1':(24,58.3),'C2':(41,58.3),'C4':(53.5,58.3),'C5':(72.5,58.3),'C6':(95.4,58.3),'C3':(45.5,25.4),'U1':(24.3,1.6),'U2':(40.7,49.6),'U3':(40.7,1.8),'U5':(53.5,33),'U6':(72.5,16.2),'U4':(98,19),'C7':(5,7.2),'C8':(5,12.2),'X1':(13.6,7.6),'SW1':(9.3,43.5),'R1':(4.8,22.8),'D1':(13.6,22.8),'R2':(91.4,17.4),'C9':(74.4,1.6),'C10':(66,1.6),'C11':(74.4,12.2),'C12':(66,12.2),'U7':(83,8),'CN4':(58,17.4),'D2':(51,22),'JP1':(86,10.2),'JP2':(86,12.7),'Q1':(90.5,8.5),'R3':(90.5,1.5),'D3':(98.2,4.8),'BZ1':(48.5,30),'C13':(6.8,48)}.items(): T(ref,x,y,1.0)
T('CN1',16.6,75.2,1.0);T('CN2',54.7,75.2,1.0);T('CN3',-3.5,66,1.0)
T('TX',0.3,56.8,0.9);T('RX',0.3,59.3,0.9);T('GND',0.3,51.7,0.9)
T('ENT',82.5,10.2,0.9);T('SAIDA',82.5,5,0.9)
T('OPCIONAIS: I2C / SD / BUZZER',86,1.2,0.8)
T('REV4 PT-BR',100,1.2,0.8)
# rotulos de sinais: pares (y=67.31) acima, impares (y=64.77) abaixo
def labels(x0,ncol,d):
    for k in range(ncol):
        x=x0+2.54*k
        T(d[2*k+2],x,68.9,0.9,90); T(d[2*k+1],x,63.2,0.9,90)
labels(16.637,10,cn1); labels(54.74,20,cn2)
T('1',14.1,64.77,0.9); T('2',14.1,67.31,0.9); T('1',52.2,64.77,0.9); T('2',52.2,67.31,0.9)
def u(): return str(uuid.uuid4())
def esc(s): return s.replace('"','\\"')
o=['(kicad_pcb (version 20240108) (generator "claude") (generator_version "8.0")','(general (thickness 1.6) (legacy_teardrops no))','(paper "A3")',
'(layers (0 "F.Cu" signal) (31 "B.Cu" signal) (36 "B.SilkS" user "B.Silkscreen") (37 "F.SilkS" user "F.Silkscreen") (38 "B.Mask" user) (39 "F.Mask" user) (44 "Edge.Cuts" user) (46 "B.CrtYd" user) (47 "F.CrtYd" user))',
'(setup (pad_to_mask_clearance 0) (pcbplotparams (layerselection 0x00010fc_ffffffff) (outputdirectory "")))']
for f in fps:
    for p in f['pads']: N(p['net'])
for n,i in nets.items(): o.append(f'(net {i} "{esc(n)}")')
for f in fps:
    p0=f['pads'][0]; ax,ay=K(p0['x'],p0['y'])
    o.append(f'(footprint "Mutirao:{f["ref"]}" (layer "F.Cu") (uuid "{u()}") (at {ax} {ay})')
    o.append(f'(property "Reference" "{f["ref"]}" (at 0 -3) (layer "F.SilkS") (effects (font (size 0.1 0.1))) (hide yes))' if False else f'(property "Reference" "{f["ref"]}" (at 0 0) (layer "F.Fab") (hide yes) (effects (font (size 1 1))))')
    o.append(f'(property "Value" "{esc(f["val"])}" (at 0 0) (layer "F.Fab") (hide yes) (effects (font (size 1 1))))')
    for p in f['pads']:
        x,y=K(p['x'],p['y']); rx,ry=round(x-ax,3),round(y-ay,3)
        o.append(f'(pad "{p["num"]}" thru_hole {p["shape"]} (at {rx} {ry}) (size {p["size"]} {p["size"]}) (drill {p["drill"]}) (layers "*.Cu" "*.Mask") (net {N(p["net"])} "{esc(p["net"])}") (uuid "{u()}"))')
    o.append(')')
for x,y,d in holes:
    ax,ay=K(x,y)
    o.append(f'(footprint "Mutirao:FURO" (layer "F.Cu") (uuid "{u()}") (at {ax} {ay}) (property "Reference" "H" (at 0 0) (layer "F.Fab") (hide yes) (effects (font (size 1 1)))) (pad "" np_thru_hole circle (at 0 0) (size {d} {d}) (drill {d}) (layers "*.Cu" "*.Mask") (uuid "{u()}")))')
for s,x,y,sz,rot,layer in texts:
    ax,ay=K(x,y)
    o.append(f'(gr_text "{esc(s)}" (at {ax} {ay} {rot}) (layer "{layer}") (uuid "{u()}") (effects (font (size {sz} {sz}) (thickness {round(sz*0.15,2)})) (justify {"left" if rot==90 else "left"})))')
X0,X1,Y0,Y1=-5.5,112.5,0.0,TOP
for a,b in (((X0,Y0),(X1,Y0)),((X1,Y0),(X1,Y1)),((X1,Y1),(X0,Y1)),((X0,Y1),(X0,Y0))):
    ax,ay=K(*a); bx,by=K(*b)
    o.append(f'(gr_line (start {ax} {ay}) (end {bx} {by}) (layer "Edge.Cuts") (stroke (width 0.1) (type default)) (uuid "{u()}"))')
o.append(')')
# re-emit nets header fixed (nets created lazily): rebuild
txt='\n'.join(o)
hdr=[l for l in o if l.startswith('(net ')]
extra=''.join(f'(net {i} "{esc(n)}")\n' for n,i in nets.items() if f'(net {i} "{esc(n)}")' not in hdr)
txt=txt.replace('(setup',extra+'(setup',1) if False else txt
open('/tmp/kc/out/Placa_Mutirao_8031_rev4_v1.01.kicad_pcb','w').write(txt)
import csv
with open('/tmp/kc/out/netlist_rev4_v1.01.csv','w',newline='') as fh:
    w=csv.writer(fh); w.writerow(['rede','pino'])
    for f in fps:
        for p in f['pads']: w.writerow([p['net'],f"{f['ref']}.{p['num']}"])
print(len(fps),len(nets))
