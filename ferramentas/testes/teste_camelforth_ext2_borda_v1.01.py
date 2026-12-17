import sys
sys.argv=['x','16']
src=open('/tmp/cfx2/teste_ext2.py').read()
exec(src.split("files={'T.FS'")[0])
import struct
def poke(addr,data):
    for i,b in enumerate(data): c.b.sram[addr+i]=b
# ---- disco pequeno: poucos clusters de 8 KB
img=make_fs(kind=16,spc=16,total=180,nroot=512,files={})
print('clusters',img.p['nclus'])
c.sd=SD(img,sdhc=True)
L('SDINIT')
big=bytes((i*7)&255 for i in range(7000)); poke(0x2800,big)
n=img.p['nclus']
for k in range(n):
    L('10240 7000 SAVE F%d.BIN'%k)
fl=read_files(img); chk(len(fl)==n and all(fl['F%d.BIN'%k]==big for k in range(n)),'enche o disco (%d arquivos de 1 cluster)'%n); chk(fsck(img),'fsck disco cheio')
o=L('10240 100 SAVE EXTRA.BIN'); chk('SD cheio' in o,'SAVE em disco cheio aborta'); chk('EXTRA.BIN' not in read_files(img),'nao deixou entrada'); chk(fsck(img),'fsck: sem cluster orfao apos falha')
o=L('KILL F0.BIN'); o=L('10240 100 SAVE EXTRA.BIN'); chk(read_files(img).get('EXTRA.BIN')==big[:100],'depois de KILL ha espaco'); chk(fsck(img),'fsck')
# arquivo que precisa de mais clusters do que ha livres (falha no meio)
o=L('KILL EXTRA.BIN'); 
poke(0x2800,bytes(60000%256 for _ in range(1)))
o=L('10240 40000 SAVE GRANDE.BIN'); chk('SD cheio' in o,'arquivo maior que o espaco livre aborta'); chk('GRANDE.BIN' not in read_files(img),'sem entrada'); chk(fsck(img),'fsck: cadeia parcial liberada')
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
