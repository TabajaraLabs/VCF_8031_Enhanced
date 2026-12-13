import subprocess,re
from term import *
lines="""NOP
AJMP 2123H
LJMP 3456H
RR A
INC A
INC 30H
INC @R0
INC R7
JBC 20H.3,@@
ACALL 2345H
LCALL 0C000H
RRC A
DEC A
DEC 0A0H
DEC @R1
DEC R3
JB 2FH.7,@@
RET
RL A
ADD A,#5AH
ADD A,45H
ADD A,@R1
ADD A,R5
JNB P1.0,@@
RETI
RLC A
ADDC A,#1
ADDC A,SBUF
ADDC A,@R0
ADDC A,R0
JC @@
ORL 40H,A
ORL 40H,#0F0H
ORL A,#3
ORL A,TMOD
ORL A,@R1
ORL A,R6
JNC @@
ANL 41H,A
ANL P1,#0FH
ANL A,#0FH
ANL A,R2
ANL A,@R0
JZ @@
XRL 30H,A
XRL 30H,#55H
XRL A,#0FFH
XRL A,31H
XRL A,R1
JNZ @@
ORL C,20H.0
JMP @A+DPTR
MOV A,#0
MOV 30H,#7
MOV @R1,#9
MOV R4,#80H
SJMP @@
ANL C,PSW.7
MOVC A,@A+PC
DIV AB
MOV 40H,41H
MOV P1,@R0
MOV P2,R5
MOV DPTR,#1234H
MOV 22H.1,C
MOVC A,@A+DPTR
SUBB A,#1
SUBB A,R7
ORL C,/20H.0
MOV C,SCON.0
INC DPTR
MUL AB
MOV @R0,30H
MOV R3,TH0
ANL C,/P1.7
CPL 25H.2
CPL C
CJNE A,#5,@@
CJNE A,30H,@@
CJNE @R0,#1,@@
CJNE R2,#2,@@
PUSH ACC
CLR 20H.0
CLR C
SWAP A
XCH A,30H
XCH A,@R1
XCH A,R7
POP DPL
SETB 21H.4
SETB C
DA A
DJNZ 30H,@@
XCHD A,@R0
DJNZ R7,@@
MOVX A,@DPTR
MOVX A,@R1
CLR A
MOV A,0A5H
MOV A,@R0
MOV A,R2
MOVX @DPTR,A
MOVX @R0,A
CPL A
MOV 0B0H,A
MOV @R1,A
MOV R7,A
MOV A,B
MOV A,ACC""".split('\n')
t=T(); t.run(3_000_000,1_500_000); t.out()
t.c.inject(b' ',9600); t.run(500000,200000); t.out()
t.c.fast_tx=True
src="\tORG 2000H\n"+"\n".join("\t"+l.replace("@@","$") for l in lines)+"\n\tEND\n"
open('/tmp/at.a51','w').write(src)
r=subprocess.run(['python3','/tmp/asm51.py','/tmp/at.a51','-o','/tmp/at.hex','-l','/tmp/at.lst'],capture_output=True,text=True); print(r.stdout[-300:],r.stderr[-500:])
ref=read_ihex('/tmp/at.hex')
# lista (endereco, bytes) por linha do listing
lst=[]
for l in open('/tmp/at.lst'):
    m=re.match(r'^([0-9A-F]{4})  ([0-9A-F]+)\s',l)
    if m: lst.append((int(m.group(1),16),bytes.fromhex(m.group(2))))
t.pos=len(t.c.text())
t.c.inject(b'A 2000\r',9600); t.run(3_000_000,300000)
addr=0x2000; bad=0
for i,l in enumerate(lines):
    # sincronizar endereco: o monitor avanca sozinho
    t.c.inject((l.replace('@@','%04XH'%lst[i][0])+'\r').encode(),9600); t.run(3_000_000,300000)
    out=t.out()
    exp=lst[i][1]
    got=bytes(t.b.sram[lst[i][0]:lst[i][0]+len(exp)])
    if got!=exp or '?' in out.split(l)[-1][:6]:
        bad+=1; print('DIF',l,'esperado',exp.hex(),'obtido',got.hex(), repr(out[-30:]))
print('linhas',len(lines),'ruins',bad)
