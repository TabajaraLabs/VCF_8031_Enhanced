from term import *
ajuda=open('/tmp/aj/ajuda_mutirao_v1.01.bin','rb').read()
def c(t,cmd,q=300000):
    o=t.send(cmd+'\r',q); print('>>',cmd,'\n',o); return o
# 1) sem arquivo na EEPROM
t=T(); t.run(3_000_000,1_500_000); t.out()
t.c.inject(b' ',9600); t.run(500000,200000); t.out()
o1=c(t,'?'); o2=c(t,'? D'); 
assert 'ajuda do comando' in o1 and 'sem ajuda' in o2
# 2) com o arquivo gravado em B800 (carga direta na EEPROM simulada)
ee={0xB800+i:b for i,b in enumerate(ajuda)}
t=T(ee=ee); t.run(3_000_000,1_500_000); t.out()
t.c.inject(b' ',9600); t.run(500000,200000); t.out()
ok=True
for k,esp in (('D','mostra memoria'),('L','XMODEM'),('@','data e hora'),('P','protege'),('A','monta'),('Z','autoteste'),('Y','baud')):
    o=c(t,'? '+k); ok&= esp in o
o=c(t,'?q'); ok&='RAM' in o and 'APAGA' in o     # sem espaco, minuscula
o=c(t,'? 5'); ok&='ajuda do comando' in o          # nao e letra: resumo
o=c(t,'? ['); ok&=True
o=c(t,'D 2000 2003'); ok&='2000' in o               # monitor segue vivo
print('RESULTADO', 'PASS' if ok else 'FAIL')
