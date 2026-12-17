import re,sys
out=[]
for ln in open('camel51_mutirao_v1.02.asm').read().split('\n'):
    ln=ln.replace('\t','    ')
    # comentarios ;
    inq=None;pos=-1
    for i,ch in enumerate(ln):
        if inq:
            if ch==inq: inq=None
        elif ch in '"\'': inq=ch
        elif ch==';': pos=i;break
    code,sc,com=(ln[:pos],';',ln[pos+1:]) if pos>=0 else (ln,'','')
    # strings "..." -> '...'
    def q(m):
        return "'"+m.group(1).replace("'","''")+"'"
    code=re.sub(r'"([^"]*)"',q,code)
    c=code.strip()
    m=re.match(r'^(\w+):?\s*(.*)$',c)
    lab=''
    rest=c
    mm=re.match(r'^([A-Za-z_]\w*):\s*(.*)$',c)
    if mm: lab=mm.group(1)+':'; rest=mm.group(2)
    r=rest.strip()
    if r.startswith('.'):
        d,_,a=r.partition(' ')
        d=d.lower(); a=a.strip()
        if d=='.equ':
            n,_,v=a.partition(','); r=f'{n.strip()} EQU {v.strip()}'
        elif d=='.set':
            n,_,v=a.partition(','); r=f'{n.strip()} SET {v.strip().replace("*","$")}'
        elif d=='.org': r='ORG '+a
        elif d=='.drw': r='DB '+', '.join(f'LOW({x.strip()}), HIGH({x.strip()})' for x in a.split(','))
        elif d=='.dw': r='DW '+a
        elif d=='.db': r='DB '+a
        elif d=='.skip': r='DS '+a
        else: r='; ??? '+r
    r=r.replace('*+','$+')
    line=(lab+' ' if lab else '')+r
    if com or sc: line=(line.rstrip()+'  ;'+com) if line.strip() else ';'+com
    out.append(line)
open('camel51_mutirao.a51','w').write('\n'.join(out)+'\n')
