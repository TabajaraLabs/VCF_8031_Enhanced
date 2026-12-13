import sys; sys.path.insert(0,'/tmp/sd')
from t_wr import *
# disco pequeno: FAT16 com poucos clusters (spc 1), total 4200 setores -> ~4100 clusters; enche com arquivos
im=make_fs(kind=16,total=330,spc=1,files={'LEIAME.TXT':b'x'*100},nroot=128)
print('maxcl', None)
exp={'LEIAME.TXT':b'x'*100}
big=prog(300,b'ENCHE')    # ~14 KB = 28 clusters
n=0; res=None
for i in range(80):
    nm='F%02d.BAS'%i
    r=run(im,True,1,nm,big,cyc=60_000_000)
    res=r[2]
    if res==0: exp[nm]=big; n+=1
    else: print('parou em',nm,'codigo',res, 'maxcl',int.from_bytes(bytes(r[4].sram[0x7FAF:0x7FB3]),'big')); break
check(im,exp,'cheio: arquivos=%d'%n)
# apos encher, apagar um e salvar menor deve funcionar
r=run(im,True,2,'F03.BAS'); exp.pop('F03.BAS'); print('kill',r[2]); check(im,exp,'apos kill')
r=run(im,True,1,'PEQ.BAS',prog(5)); print('save pequeno',r[2]); 
if r[2]==0: exp['PEQ.BAS']=prog(5)
check(im,exp,'apos save peq')
