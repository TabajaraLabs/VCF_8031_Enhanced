import sys
sys.argv=['x','16']
src=open('/tmp/cfx2/teste_ext2.py').read()
exec(src.split("files={'T.FS'")[0])
import struct
def poke(addr,data):
    for i,b in enumerate(data): c.b.sram[addr+i]=b

import struct
def poke(addr,data):
    for i,b in enumerate(data): c.b.sram[addr+i]=b
# ---- diretorio cheio
img=make_fs(kind=16,spc=4,total=40960,nroot=16,files={'F%02d.TXT'%i:b'x' for i in range(16)})
c.sd=SD(img,sdhc=True); L('SDINIT',)
o=L('10240 10 SAVE NOVO.TXT'); chk('dir cheio' in o,'diretorio cheio aborta'); chk(fsck(img),'fsck')
o=L('KILL F05.TXT'); o=L('10240 10 SAVE NOVO.TXT'); chk('NOVO.TXT' in read_files(img),'reaproveita entrada apagada'); chk(fsck(img),'fsck')
o=L('10240 10 SAVE minusc.txt'); chk('MINUSC.TXT' not in read_files(img),'sem espaco: diretorio ainda cheio')
o=L('KILL F06.TXT'); o=L('10240 10 SAVE minusc.txt'); chk('MINUSC.TXT' in read_files(img),'nome em minusculas vira maiusculo')
# nome sem extensao e nome longo truncado
o=L('KILL F07.TXT'); o=L('10240 5 SAVE SEMEXT'); chk('SEMEXT' in read_files(img),'nome sem extensao')
o=L('KILL F08.TXT'); o=L('10240 5 SAVE ABCDEFGHIJK.TXTX'); print(list(read_files(img))); chk('ABCDEFGH.TXT' in read_files(img),'nome longo truncado em 8.3')
print('RESULTADO:','PASSOU' if ok else 'FALHOU')
