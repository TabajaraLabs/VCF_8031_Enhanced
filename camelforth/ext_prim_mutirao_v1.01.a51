
; =====================================================================
; EXTENSAO DO CAMELFORTH PARA A PLACA MUTIRAO (slot 1, A000h)
; Primitivas em assembly: I2C, SPI, tom e atraso.  Pinos (CN1):
;   I2C : SDA=P1.0  SCL=P1.1        SPI: SCK=P1.2 MOSI=P1.3 MISO=P1.4
;   SD  : CS=P3.3                   Buzzer: P3.5
; Convencao: DPTR = topo da pilha, R0 = ponteiro da pilha, R6/R7 = indice
; do DO..LOOP (nao podem ser alterados).
; =====================================================================
        ORG 0A000H
        ljmp 0000H              ; se alguem der "B 1": volta ao monitor
        DB 'F','X'              ; assinatura (A003)
XLATEST: DB 0,0                 ; A005: LATEST (preenchido na montagem)
XDP:    DB 0,0                  ; A007: DP     (idem)

xdly:   ret

DB LOW(link), HIGH(link)
link SET $+1
DB 0,8,'I2CSTART'
I2CSTART: setb p1.0
        setb p1.1
        lcall xdly
        clr p1.0
        lcall xdly
        clr p1.1
        ret

DB LOW(link), HIGH(link)
link SET $+1
DB 0,7,'I2CSTOP'
I2CSTOP: clr p1.0
        lcall xdly
        setb p1.1
        lcall xdly
        setb p1.0
        lcall xdly
        ret

; I2CPUT ( c -- nak )   envia um byte; 0 = ACK, -1 = NAK
DB LOW(link), HIGH(link)
link SET $+1
DB 0,6,'I2CPUT'
I2CPUT: mov a,dpl
        mov r2,#8
ip1:    rlc a
        mov p1.0,c
        lcall xdly
        setb p1.1
        lcall xdly
        clr p1.1
        djnz r2,ip1
        setb p1.0
        lcall xdly
        setb p1.1
        lcall xdly
        mov c,p1.0
        clr p1.1
        subb a,acc              ; A = -C
        mov dpl,a
        mov dph,a
        ret

; I2CGET ( nak -- c )   le um byte; nak<>0 envia NAK (ultimo byte)
DB LOW(link), HIGH(link)
link SET $+1
DB 0,6,'I2CGET'
I2CGET: mov r3,#0
        mov a,dpl
        orl a,dph
        jz ig0
        mov r3,#1
ig0:    setb p1.0
        clr a
        mov r2,#8
ig1:    lcall xdly
        setb p1.1
        lcall xdly
        mov c,p1.0
        rlc a
        clr p1.1
        djnz r2,ig1
        mov r4,a
        mov a,r3
        rrc a
        mov p1.0,c
        lcall xdly
        setb p1.1
        lcall xdly
        clr p1.1
        setb p1.0
        mov dpl,r4
        mov dph,#0
        ret

; SPIX ( c -- c )   troca um byte pelo SPI modo 0 (MSB primeiro)
DB LOW(link), HIGH(link)
link SET $+1
DB 0,4,'SPIX'
SPIX:   mov a,dpl
        mov r2,#8
sp1:    rlc a
        mov p1.3,c
        setb p1.2
        mov c,p1.4
        clr p1.2
        djnz r2,sp1
        rlc a
        mov dpl,a
        mov dph,#0
        ret

; SDCS ( f -- )   CS do cartao: 0 = selecionado, <>0 = livre
DB LOW(link), HIGH(link)
link SET $+1
DB 0,4,'SDCS'
SDCS:   mov a,dpl
        orl a,dph
        jz sc0
        setb p3.3
        ljmp poptos
sc0:    clr p3.3
        ljmp poptos

; MS ( u -- )   espera u milissegundos (aprox., a 11,0592 MHz)
DB LOW(link), HIGH(link)
link SET $+1
DB 0,2,'MS'
MS:     mov a,dpl
        orl a,dph
        jz ms9
ms1:    mov r2,#2
ms2:    mov r3,#227
ms3:    djnz r3,ms3
        djnz r2,ms2
        mov a,dpl
        jnz ms4
        dec dph
ms4:    dec dpl
        mov a,dpl
        orl a,dph
        jnz ms1
ms9:    ljmp poptos

; TONE ( iters n -- )   n inversoes do pino P3.5, meio periodo = iters*2 ciclos
DB LOW(link), HIGH(link)
link SET $+1
DB 0,4,'TONE'
TONE:   mov a,dpl
        mov r5,a
        mov a,dph
        mov r4,a
        orl a,r5
        jz tn9
tn1:    movx a,@r0
        mov r3,a
        inc r0
        movx a,@r0
        mov r2,a
        dec r0
        mov a,r3
        jz tn2
        inc r2
tn2:    cpl p3.5
tn3:    djnz r3,tn3
        djnz r2,tn3
        mov a,r5
        jnz tn4
        dec r4
tn4:    dec r5
        mov a,r4
        orl a,r5
        jnz tn1
tn9:    clr p3.5
        lcall poptos
        ljmp poptos
