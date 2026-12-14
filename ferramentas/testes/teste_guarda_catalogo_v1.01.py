from term import *
t=T(); t.run(3_000_000,1_500_000); t.out()
t.c.inject(b' ',9600); t.run(500000,200000); t.out()
def c(cmd,q=300000):
    o=t.send(cmd+'\r',q); print('>>',cmd,'\n',o)
c('E FF90 55'); c('D FF90 FF93'); c('P'); c('P FF80 0'); c('P'); c('E FF90 55'); c('D FF90 FF93')
c('P FF80'); c('E FF90 66'); c('D FF90 FF93')
c('F FF00 FFFF 00'); c('L FF00')
c('J 2 TESTE'); c('J'); c('V 1 8000'); c('V'); c('Z',3_000_000)
c('F 8000 8003 AA'); c('D 8000 8003')
t.c.inject(b' ',9600); t.run(500000,200000); t.out()
def c(cmd,q=300000):
    o=t.send(cmd+'\r',q); print('>>',cmd,'\n',o)
c('J 2 TESTE'); c('J'); c('J 1'); c('V 1 8123'); c('V'); c('P E000'); c('J 3 XX'); c('E FFA0 11'); c('P E000 0'); c('P FF80 0');c('E FFA0 11'); c('D FFA0 FFA1')
c('P'); c('Z',3_000_000)
# BEL
c('A 2000'); c('MOV A,#07h'); c('LCALL 012Eh'); c('RET'); c('.')
t.tog=[]; 
tog=[]; last=[t.c.sfr[0x30]>>5&1]
orig=t.c.step
def st():
    orig()
    v=t.c.sfr[0x30]>>5&1
    if v!=last[0]: tog.append(t.c.cyc); last[0]=v
t.c.step=st
print('P3.5 inicial', last[0])
c('G 2000',600000)
per=[tog[i+2]-tog[i] for i in range(0,len(tog)-2,2)]
print('toggles',len(tog),'freq %.0f Hz'%(11059200/12/(sum(per)/len(per))),'dur %.0f ms'%((tog[-1]-tog[0])*12/11059200*1000),'pino final',last[0])
print(repr(t.c.text()[-30:]))
