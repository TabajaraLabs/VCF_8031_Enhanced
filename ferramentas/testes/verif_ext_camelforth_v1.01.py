# Verificador estatico das extensoes: confere se todo desvio (jz/jnz/sjmp) cai numa fronteira de instrucao dentro da propria palavra.
import sys
def verif(path,base,latest,names_only=None):
    b=open(path,'rb').read()
    def g(a): return b[a-base]
    ws=[]; a=latest
    while a>=base+9:
        ln=g(a); name=bytes(b[a-base+1:a-base+1+ln]).decode('latin1')
        link=g(a-3)|(g(a-2)<<8)
        ws.append((a+1+ln,name,a-3)); a=link
    ws.sort(); bad=0
    for i,(st,name,hdr) in enumerate(ws):
        end=ws[i+1][2] if i+1<len(ws) else base+len(b)
        pcs=set(); br=[]; pc=st
        if g(st)==0x12 and ((g(st+1)<<8)|g(st+2))==0x80D1: continue   # variavel/constante
        while pc<end:
            pcs.add(pc); op=g(pc)
            if op==0x12:
                t=(g(pc+1)<<8)|g(pc+2); pc+=3
                if t==0x8072: pc+=2
                elif t==0x8CA1 or t==0x8CB7: pc+=1+g(pc)
            elif op in (0x60,0x70,0x80):
                rel=g(pc+1); rel-=256 if rel>127 else 0; br.append((pc,pc+2+rel)); pc+=2
            elif op==0x22: pc+=1
            elif op==0x02: pc+=3
            else: pc+=1
        pcs.add(pc)
        for p,t in br:
            if t not in pcs or not (st<=t<=end):
                print('DESVIO RUIM em %s: %04X -> %04X'%(name,p,t)); bad+=1
        # alcance
    print('verificadas %d palavras, %d desvios ruins'%(len(ws),bad)); return bad
if __name__=='__main__':
    verif(sys.argv[1],int(sys.argv[2],16),int(sys.argv[3],16))
