# Listagem comentada do CamelForth na Placa Mutirão (v1.01)

Este documento acompanha o `Manual_CamelForth_Mutirao_v1.01`. Ele reúne:

1. o que foi **alterado** no fonte original do CamelForth para a placa;
2. o **gancho** `EXTINIT` que liga a extensão;
3. o código em **assembly** das primitivas da extensão (comentado);
4. o código em **Forth** da extensão (comentado, em português);
5. como ler a **listagem completa do kernel** (`Listagem_CamelForth_kernel_v1.03.pdf`, gerada pelo montador, com endereços e bytes de cada linha).

O fonte do kernel é o `camel51_mutirao_v1.03.asm` (sintaxe `as31`, comentários originais do Brad Rodriguez em inglês) e o `camel51_mutirao_v1.03.a51` (a mesma coisa convertida para o `asm51` do projeto).

---

## 1. Alterações no CamelForth original (fork `jamesbowman/8051forth`, v1.6)

| # | Alteração | Motivo |
|---|---|---|
| 1 | `.org 0x8000` antes do `ljmp reset` | o kernel mora no slot 0 da EEPROM (8000h), iniciado pelo monitor |
| 2 | `coderam = 0x2000`, `dataram = 0x6000` | RAM de 2000–5FFF para código do usuário e 6000–79FF para dados (a SRAM 62256 aparece como código e como dados) |
| 3 | `UPHI = 0x7B` | área do usuário em 7B00h; TIB em 7A80h, pilha de parâmetros 7B80–7BFF, HOLD/PAD 7C00/7C28, pilha do LEAVE 7C80–7CFF |
| 4 | `EMIT` e `KEY` voltaram a esperar `TI`/`RI` | no fork original a espera estava comentada, o que perde caracteres no hardware real |
| 5 | nova palavra `BYE` (`ljmp 0x0000`) | volta ao monitor |
| 6 | nova chamada `lcall EXTINIT` no `COLD`, antes do banner | liga a extensão do slot 1 se ela existir |
| 7 | rotina `EXTINIT` (abaixo) | copia `LATEST` e `DP` da extensão para a área do usuário |

Detalhe do conversor (`conv_as31_para_asm51_v1.01.py`): `.drw a,b` virou `DB LOW(a),HIGH(a),...` porque o `DW` do `asm51` é big-endian e o CamelForth é little-endian.

## 2. Convenções do kernel (necessárias para escrever primitivas)

| Registrador | Uso |
|---|---|
| `DPTR` | topo da pilha de parâmetros (TOS) |
| `R0` | ponteiro da pilha de parâmetros (na RAM externa; o byte alto é `P2`) |
| `reg 08h` | `UP`, parte alta do ponteiro da área do usuário |
| `SP` | pilha de retorno (RAM interna a partir de 09h) |
| `R6`/`R7` | índice do `DO..LOOP` — **devem ser preservados** |
| `A`, `B`, `R1`–`R5` | temporários livres |

Rotinas úteis do kernel: `pushtos` (empilha o TOS antigo, deixando DPTR livre para o novo valor) e `poptos` (descarta o TOS e traz o próximo da pilha para DPTR). Células de 16 bits, **little-endian**.

## 3. O gancho `EXTINIT`

```
; EXTINIT: se houver uma extensao no slot 1 (A000h), copia o ultimo nome do
; dicionario (LATEST) e o ponteiro de dados (DP) dela para a area do usuario.
; Formato: A000 LJMP 0000 (inofensivo se alguem der B 1) | A003 'F' 'X' |
;          A005 LATEST lo,hi | A007 DP lo,hi
; Nao mexe em R0 (pilha), R6, R7.
EXTINIT: mov dptr,#0xA003
        clr a
        movc a,@a+dptr
        cjne a,#0x46,exti_x
        mov dptr,#0xA004
        clr a
        movc a,@a+dptr
        cjne a,#0x58,exti_x
        mov dptr,#0xA005
        mov r4,#14              ; LATEST = U+14
        acall exti_c
        mov r4,#8               ; DP = U+8
exti_c: mov r5,#2               ; copia 2 bytes do codigo (DPTR) para U+R4
exti_l: clr a
        movc a,@a+dptr
        inc dptr
        mov r3,a
        push dpl
        push dph
        mov dph,UP
        mov dpl,r4
        mov a,r3
        movx @dptr,a
        pop dph
        pop dpl
        inc r4
        djnz r5,exti_l
exti_x: ret
```

O formato do cabeçalho do slot 1 está na seção 11 do manual.

## 4. Primitivas em assembly da extensão

```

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

```

## 5. Palavras em Forth da extensão

```forth
\ =====================================================================
\ EXTENSAO DO CAMELFORTH PARA A PLACA MUTIRAO  -  versao 1.01
\ Palavras em Forth (a parte em assembly esta em ext_prim_mutirao_v1.01.a51)
\ Slot 1 da EEPROM (A000h-B7FFh).  Este arquivo e o texto-fonte que foi
\ compilado pelo proprio CamelForth (no emulador) para gerar o binario.
\
\ Convencoes:  ( a b -- c )  efeito na pilha;  "end7" = endereco I2C de 7 bits;
\ numeros de 32 bits ("duplos") ficam na pilha como  lo hi  (hi no topo).
\ NOTA: dentro de um DO..LOOP nao use >R antes de I (no CamelForth o I le
\ o topo da pilha de retorno).
\ =====================================================================

\ ---- utilidades ----
\ D+  soma dois numeros de 32 bits (lo hi lo hi -- lo hi); a transposicao e detectada comparando a soma com um dos operandos.
: D+ ( al ah bl bh -- sl sh ) >R ROT OVER + SWAP OVER SWAP U< NEGATE ROT + R> + ;
\ D@ / D!  leem e gravam um numero de 32 bits em dois cells consecutivos (lo no endereco menor).
: D@ ( a -- lo hi ) DUP @ SWAP 2 + @ ;
: D! ( lo hi a -- ) ROT OVER ! 2 + ! ;
\ DVAR  define uma variavel de 32 bits (dois cells zerados).
: DVAR ( -- ) CREATE 0 , 0 , ;
\ D*U  multiplica um numero de 32 bits por um de 16 bits (resultado truncado em 32 bits).
: D*U ( lo hi u -- lo hi ) >R SWAP R@ UM* ROT R> * + ;
\ BEEP ( hz ms -- )  toca o buzzer em P3.5.  n = hz*ms/500 inversoes (par);
\ iters = 230400/hz - 12 voltas do laco de atraso da primitiva TONE (12 = custo fixo).
\ Faixa: 40 a 10239 Hz.  hz*ms deve ser menor que 32,7 milhoes.
: BEEP ( hz ms -- )
  OVER 40 10240 WITHIN INVERT ABORT" BEEP?"
  OVER >R UM* 500 UM/MOD NIP -2 AND
  33792 3 R> UM/MOD NIP 12 - SWAP TONE ;
\ ---- RTC (DS1307 / DS3231, endereco 68h) ----
\ ---- RELOGIO (DS1307 / DS3231, endereco 68h = D0h escrita / D1h leitura) ----
\ RTCCK  se o RTC nao der ACK, solta o barramento e aborta com "RTC?".
: RTCCK ( nak -- ) IF I2CSTOP -1 ABORT" RTC?" THEN ;
\ BCD>BIN / BIN>BCD  conversao entre BCD e binario (registradores 0 a 6).
: BCD>BIN ( b -- n ) DUP 4 RSHIFT 10 * SWAP 15 AND + ;
: BIN>BCD ( n -- b ) 10 /MOD 4 LSHIFT OR ;
\ RTCRAW@ ( reg -- byte )  le o registrador bruto;  RTCRAW! ( byte reg -- ) grava.
: RTCRAW@ ( reg -- b )
  I2CSTART 208 I2CPUT RTCCK I2CPUT RTCCK
  I2CSTART 209 I2CPUT RTCCK -1 I2CGET I2CSTOP ;
: RTCRAW! ( b reg -- )
  I2CSTART 208 I2CPUT RTCCK I2CPUT RTCCK I2CPUT RTCCK I2CSTOP ;
\ RTCR ( reg -- n )  le com conversao BCD (reg 0-6; mascara CH no reg 0 e o bit 12/24h no reg 2).
\ RTCW ( n reg -- )  grava convertendo para BCD (reg 0-6); reg >= 7 e RAM do DS1307, sem conversao.
\ Registradores: 0 seg, 1 min, 2 hora, 3 dia da semana, 4 dia, 5 mes, 6 ano.
: RTCR ( reg -- n )
  DUP RTCRAW@ OVER 0= IF 127 AND THEN OVER 2 = IF 63 AND THEN
  SWAP 7 < IF BCD>BIN THEN ;
: RTCW ( n reg -- ) DUP 7 < IF SWAP BIN>BCD SWAP THEN RTCRAW! ;
\ .2D ( n -- )  imprime 2 digitos;  .HORA imprime hh:mm:ss.
: .2D ( n -- ) 0 <# # # #> TYPE ;
: .HORA ( -- ) 2 RTCR .2D 58 EMIT 1 RTCR .2D 58 EMIT 0 RTCR .2D ;
\ ---- LCD HD44780 via PCF8574 (P0=RS P1=RW P2=E P3=luz P4-7=D4-D7) ----
\ ---- LCD HD44780 em 4 bits atras de um PCF8574 (mesma fiacao da extensao do BASIC) ----
\ Bits do PCF8574: P0=RS P1=RW(E2 nos LCDs 40x4) P2=E P3=luz P4..P7=D4..D7
VARIABLE LCDA  VARIABLE LCDEM  VARIABLE LCDRS  VARIABLE LCDTYP
VARIABLE LCDCOLS  VARIABLE LCDROWS  VARIABLE LCDROW  VARIABLE LCDCOL
\ LCDPCF envia um byte ao PCF8574;  LCDNIB envia um nibble com pulso em E;
\ LCDSEND envia byte (dois nibbles) com RS; LCDCMD / LCDDAT = comando / dado.
: LCDPCF ( b -- ) I2CSTART LCDA @ I2CPUT DROP I2CPUT DROP I2CSTOP ;
: LCDNIB ( b -- ) 8 OR LCDRS @ OR DUP LCDPCF LCDEM @ OR DUP LCDPCF 249 AND LCDPCF ;
: LCDSEND ( b rs -- ) LCDRS ! DUP 240 AND LCDNIB 4 LSHIFT 240 AND LCDNIB 2 MS ;
: LCDCMD ( b -- ) 0 LCDSEND ;
: LCDDAT ( b -- ) 1 LCDSEND ;
\ LCDHW  sequencia de inicializacao do controlador (modo 4 bits, 2 linhas, display ligado, cursor sem piscar).
: LCDHW ( -- )
  0 LCDRS ! 3 0 DO 48 LCDNIB 5 MS LOOP 32 LCDNIB 5 MS
  40 LCDCMD 12 LCDCMD 6 LCDCMD ;
\ LCDCLR  limpa o LCD (nos 40x4 limpa os dois controladores) e zera a posicao.
: LCDCLR ( -- )
  LCDTYP @ IF 2 LCDEM ! 1 LCDCMD 4 LCDEM ! THEN
  1 LCDCMD 0 LCDROW ! 0 LCDCOL ! ;
\ LCDADR / LCDGOTO  enderecos DDRAM: linha 0=00h, 1=40h, 2=14h, 3=54h; nos 40x4 as linhas 2-3 estao no 2o controlador.
: LCDADR ( row -- off ) DUP 1 AND 64 * SWAP 2 AND 10 * + ;
: LCDGOTO ( col row -- )
  DUP LCDROW ! OVER LCDCOL !
  4 LCDEM ! LCDTYP @ IF DUP 2 AND IF 2 LCDEM ! THEN 1 AND THEN
  LCDADR + 128 OR LCDCMD ;
\ LCDPOS ( linha coluna -- )  mesma ordem do BASIC.
: LCDPOS ( linha coluna -- ) SWAP LCDGOTO ;
: LCDNL ( -- ) LCDROW @ 1+ DUP LCDROWS @ = IF DROP 0 THEN 0 SWAP LCDGOTO ;
\ LCDCHR ( c -- )  escreve um caractere: 10 ignora, 13 vai para o inicio da proxima linha, 12 limpa;
\ passando do fim da linha, continua na proxima.
: LCDCHR ( c -- )
  DUP 10 = IF DROP EXIT THEN
  DUP 13 = IF DROP LCDNL EXIT THEN
  DUP 12 = IF DROP LCDCLR EXIT THEN
  LCDCOL @ LCDCOLS @ < INVERT IF LCDNL THEN
  LCDDAT 1 LCDCOL +! ;
\ LCDTYPE ( a u -- )  escreve u caracteres;  LCD. ( n -- )  escreve um numero com sinal e um espaco.
: LCDTYPE ( a u -- ) ?DUP IF 0 DO DUP C@ LCDCHR 1+ LOOP THEN DROP ;
: LCD. ( n -- ) DUP >R ABS 0 <# #S R> SIGN #> LCDTYPE 32 LCDCHR ;
\ LCDINIT ( end7 tipo -- )  tipo = colunas*100 + linhas: 1602, 2002, 2004, 4002, 4004. Ex.: 39 1602 LCDINIT  (39 = 27h).
: LCDINIT ( end7 tipo -- )
  100 /MOD LCDCOLS ! LCDROWS !
  LCDCOLS @ DUP 16 = OVER 20 = OR SWAP 40 = OR INVERT ABORT" LCD tipo?"
  LCDROWS @ DUP 2 = SWAP 4 = OR INVERT ABORT" LCD tipo?"
  1 LSHIFT LCDA !
  LCDCOLS @ 40 = LCDROWS @ 4 = AND 1 AND LCDTYP !
  I2CSTART LCDA @ I2CPUT I2CSTOP ABORT" LCD?"
  4 LCDEM ! 0 LCDROW ! 0 LCDCOL !
  50 MS LCDHW
  LCDTYP @ IF 2 LCDEM ! LCDHW 4 LCDEM ! THEN
  LCDCLR ;
\ ---- SD (modo SPI) ----
\ ---- CARTAO SD EM MODO SPI (SCK=P1.2 MOSI=P1.3 MISO=P1.4 CS=P3.3) ----
VARIABLE SDHC  VARIABLE SDOK
\ SDBUF  buffer de 512 bytes em 7D00h (o mesmo do BASIC; nao use junto com o BASIC).
: SDBUF ( -- a ) 32000 ;
\ SDOFF solta o CS (+8 clocks); SDON solta e seleciona;  SDWAIT espera a resposta R1 (ate 32 bytes).
: SDOFF ( -- ) 1 SDCS 255 SPIX DROP ;
: SDON ( -- ) SDOFF 0 SDCS 255 SPIX DROP ;
: SDWAIT ( -- r ) 255 32 0 DO DROP 255 SPIX DUP 255 <> IF LEAVE THEN LOOP ;
: SPIW ( u -- ) DUP 8 RSHIFT SPIX DROP 255 AND SPIX DROP ;
\ SDCMD ( lo hi cmd crc -- r1 )  envia um comando de 6 bytes e devolve a resposta.
: SDCMD ( lo hi cmd crc -- r ) >R 64 OR SPIX DROP SPIW SPIW R> SPIX DROP SDWAIT ;
: SD4 ( -- ) 4 0 DO 255 SPIX DROP LOOP ;
\ SDINIT  CMD0, CMD8, ACMD41 (HCS), CMD58 (detecta SDHC) e, se for SDSC, CMD16=512.
: SDINIT ( -- )
  0 SDOK ! 0 SDHC !
  1 SDCS 10 0 DO 255 SPIX DROP LOOP
  SDON
  0 0 0 149 SDCMD 1 <> ABORT" SD sem cartao"
  426 0 8 135 SDCMD 1 = IF SD4 THEN
  2000 0 DO
    0 0 55 1 SDCMD DROP 0 16384 41 1 SDCMD
    0= IF LEAVE THEN 1 MS
  LOOP
  0 0 55 1 SDCMD DROP 0 16384 41 1 SDCMD ABORT" SD init"
  0 0 58 1 SDCMD DROP 255 SPIX 64 AND IF -1 SDHC ! THEN 3 0 DO 255 SPIX DROP LOOP
  SDHC @ INVERT IF SDOFF SDON 512 0 16 1 SDCMD DROP THEN
  SDOFF -1 SDOK ! ;
\ SDENS  inicia o cartao uma vez so (usado por SDREAD, SDWRITE, FILES e SLOAD).
: SDENS ( -- ) SDOK @ INVERT IF SDINIT THEN ;
\ LBA>ARG  SDSC usa endereco em bytes (setor*512); SDHC usa o numero do setor.
: LBA>ARG ( lo hi -- lo hi )
  SDHC @ INVERT IF 9 LSHIFT OVER 7 RSHIFT OR SWAP 9 LSHIFT SWAP THEN ;
\ SDTOKEN  espera o token FEh de inicio de dados.
: SDTOKEN ( -- )
  0 3000 0 DO DROP 255 SPIX DUP 255 <> IF LEAVE THEN LOOP 254 <> ABORT" SD dado" ;
\ SDREAD ( lo hi addr -- )  le o setor lo/hi (32 bits) para addr (512 bytes).
: SDREAD ( lo hi addr -- )
  SDENS >R SDON LBA>ARG 17 1 SDCMD ABORT" SD rd"
  SDTOKEN R> 512 0 DO 255 SPIX OVER C! 1+ LOOP DROP
  255 SPIX DROP 255 SPIX DROP SDOFF ;
\ SDWRITE ( lo hi addr -- )  grava 512 bytes de addr no setor lo/hi (espera o fim da gravacao).
: SDWRITE ( lo hi addr -- )
  SDENS >R SDON LBA>ARG 24 1 SDCMD ABORT" SD wr"
  255 SPIX DROP 254 SPIX DROP
  R> 512 0 DO DUP C@ SPIX DROP 1+ LOOP DROP
  255 SPIX DROP 255 SPIX DROP
  255 SPIX 31 AND 5 <> ABORT" SD wr?"
  5000 0 DO 255 SPIX 255 = IF LEAVE THEN LOOP SDOFF ;
\ ---- FAT16/FAT32 (so a raiz, nomes 8.3) ----
\ ---- FAT16 / FAT32 (somente a pasta raiz, nomes 8.3, sem nomes longos) ----
VARIABLE SPC  VARIABLE FAT32  VARIABLE ROOTSECS  VARIABLE DSTOP  VARIABLE DXT
VARIABLE FOUND  VARIABLE NP  VARIABLE LNP  VARIABLE SMF
DVAR PSTART  DVAR FATLBA  DVAR DATLBA  DVAR ROOTC  DVAR FCLU  DVAR FSIZE  DVAR REM  DVAR CUR
CREATE FNAME 12 ALLOT
CREATE LNBUF 100 ALLOT
\ SDRD le um setor para SDBUF;  W@B / D@B  leem 16 / 32 bits do SDBUF (little-endian).
: SDRD ( lo hi -- ) SDBUF SDREAD ;
: W@B ( off -- w ) SDBUF + DUP C@ SWAP 1+ C@ 256 * + ;
: D@B ( off -- lo hi ) DUP W@B SWAP 2 + W@B ;
\ FSINIT  le o setor 0 (MBR ou boot sector), acha a particao, e calcula FAT, raiz e area de dados.
: FSINIT ( -- )
  SDENS 0 0 SDRD 0 0 PSTART D!
  SDBUF C@ 235 = SDBUF C@ 233 = OR INVERT IF 454 D@B PSTART D! PSTART D@ SDRD THEN
  SDBUF 13 + C@ SPC !
  14 W@B PSTART D@ ROT 0 D+ FATLBA D!
  22 W@B ?DUP IF 0 0 FAT32 ! ELSE 36 D@B -1 FAT32 ! THEN
  SDBUF 16 + C@ D*U FATLBA D@ D+ 2DUP ROOTC D!
  17 W@B 16 / DUP ROOTSECS ! 0 D+ DATLBA D!
  FAT32 @ IF 44 D@B ROOTC D! THEN ;
\ CLU>LBA  cluster -> setor;  EOC? fim de cadeia;  NEXTCLU  proximo cluster pela FAT.
: CLU>LBA ( lo hi -- lo hi ) -2 -1 D+ SPC @ D*U DATLBA D@ D+ ;
: EOC? ( lo hi -- f )
  FAT32 @ IF 4095 = SWAP 65528 U< INVERT AND ELSE DROP 65528 U< INVERT THEN ;
: NEXTCLU ( lo hi -- lo hi )
  FAT32 @ IF
    OVER 127 AND 4 * >R
    DUP 7 RSHIFT SWAP 9 LSHIFT ROT 7 RSHIFT OR SWAP
    FATLBA D@ D+ SDRD R> SDBUF + DUP @ SWAP 2 + @ 4095 AND
  ELSE
    DROP DUP 255 AND 2 * >R 8 RSHIFT 0 FATLBA D@ D+ SDRD R> SDBUF + @ 0
  THEN ;
\ DENT / DIRSEC / DIRWALK  percorrem as entradas da raiz chamando uma palavra (xt) por entrada valida.
: DENT ( a -- )
  DUP C@ 0= IF DROP -1 DSTOP ! EXIT THEN
  DUP C@ 229 = IF DROP EXIT THEN
  DUP 11 + C@ 8 AND IF DROP EXIT THEN
  DXT @ EXECUTE ;
: DIRSEC ( lo hi -- ) SDRD 16 0 DO DSTOP @ 0= IF I 32 * SDBUF + DENT THEN LOOP ;
: DIRWALK ( xt -- )
  DXT ! 0 DSTOP !
  FAT32 @ IF
    ROOTC D@
    BEGIN
      2DUP CLU>LBA SPC @ 0 DO 2DUP I 0 D+ DIRSEC DSTOP @ IF LEAVE THEN LOOP 2DROP
      DSTOP @ IF -1 ELSE NEXTCLU 2DUP EOC? THEN
    UNTIL 2DROP
  ELSE
    ROOTC D@ ROOTSECS @ 0 DO 2DUP DIRSEC 1 0 D+ DSTOP @ IF LEAVE THEN LOOP 2DROP
  THEN ;
\ TRIM  tira espacos do fim;  DU. imprime um duplo sem sinal.
: TRIM ( a n -- a n ) BEGIN DUP IF 2DUP + 1- C@ 32 = ELSE 0 THEN WHILE 1- REPEAT ;
: DU. ( lo hi -- ) <# #S #> TYPE ;
\ SHOWENT / FILES  listam nome.ext e tamanho em bytes.
: SHOWENT ( a -- )
  DUP 8 TRIM TYPE
  DUP 8 + 3 TRIM DUP IF 46 EMIT TYPE ELSE 2DROP THEN
  2 SPACES
  DUP 11 + C@ 16 AND IF DROP ." <DIR>" ELSE 28 + DUP @ SWAP 2 + @ DU. ."  bytes" THEN CR ;
: FILES ( -- ) FSINIT ['] SHOWENT DIRWALK ;
\ UPC, MK83  convertem "nome.ext" na forma de 11 bytes do FAT (maiusculas, preenchido com espacos).
: UPC ( c -- C ) DUP 97 123 WITHIN IF 32 - THEN ;
: MK83 ( c-addr -- )
  FNAME 11 32 FILL 0 NP !
  COUNT ?DUP IF 0 DO
    DUP I + C@ UPC DUP 46 = IF DROP 8 NP !
    ELSE NP @ DUP 11 < IF FNAME + C! 1 NP +! ELSE 2DROP THEN THEN
  LOOP THEN DROP ;
\ SAME?  compara n bytes de dois enderecos.  GOTENT  guarda cluster e tamanho do arquivo achado.
: SAME? ( a1 a2 n -- f ) -1 SMF ! 0 DO OVER I + C@ OVER I + C@ <> IF 0 SMF ! THEN LOOP 2DROP SMF @ ;
: GOTENT ( a -- )
  DUP FNAME 11 SAME? OVER 11 + C@ 16 AND 0= AND
  IF DUP 26 + @ OVER 20 + @ FAT32 @ AND FCLU D!
     28 + DUP @ SWAP 2 + @ FSIZE D! -1 DSTOP ! -1 FOUND !
  ELSE DROP THEN ;
\ LNFLUSH / LNCHAR  montam uma linha do arquivo e a executam com EVALUATE ao chegar o LF.
: LNFLUSH ( -- ) LNBUF LNP @ EVALUATE 0 LNP ! ;
: LNCHAR ( c -- )
  DUP 10 = IF DROP LNFLUSH EXIT THEN
  DUP 13 = IF DROP EXIT THEN
  LNP @ 98 > ABORT" linha longa"
  LNBUF LNP @ + C! 1 LNP +! ;
\ FEEDSEC  envia um setor do arquivo (ate o tamanho restante) caractere a caractere.
: FEEDSEC ( lo hi -- )
  SDRD REM D@ SWAP DUP 512 U> ROT 0= INVERT OR IF DROP 512 THEN
  DUP >R 0 DO SDBUF I + C@ LNCHAR LOOP
  REM D@ R> NEGATE -1 D+ REM D! ;
\ SLOAD nome.ext  carrega e executa um arquivo-texto Forth do cartao (como se fosse digitado).
: SLOAD ( "nome" -- )
  BL WORD MK83 FSINIT 0 FOUND ! ['] GOTENT DIRWALK
  FOUND @ 0= ABORT" sem arquivo"
  0 LNP ! FSIZE D@ REM D! FCLU D@ CUR D!
  BEGIN REM D@ OR WHILE
    CUR D@ CLU>LBA
    SPC @ 0 DO 2DUP I 0 D+ REM D@ OR IF FEEDSEC ELSE 2DROP THEN LOOP 2DROP
    CUR D@ NEXTCLU CUR D!
  REPEAT
  LNP @ IF LNFLUSH THEN ;

```

## 6. Listagem completa do kernel

O arquivo `Listagem_CamelForth_kernel_v1.03.pdf` é a saída do montador para o kernel inteiro (8000–998B, 6540 bytes): cada linha mostra o endereço, os bytes gerados e o texto-fonte com os comentários originais. No final há a tabela de símbolos. Para achar uma palavra Forth, procure pelo nome em maiúsculas: o cabeçalho (ponteiro de ligação, byte de flags/tamanho e nome) vem logo antes do rótulo do código. A organização do fonte é:

| Trecho | Conteúdo |
|---|---|
| início | convenções de registradores, equates de memória |
| `COLD` / `ITOD` | inicialização: copia a tabela `UINIT` para a área do usuário, liga a serial a 9600 e mostra o banner |
| "primitives" | `EXIT`, `LIT`, pilha, memória (`@ ! C@ C!`), aritmética, lógica, comparações, `DO/LOOP`, `UM*`, `UM/MOD` |
| "high level" | `CREATE`, `:`, `;`, `IF/THEN/BEGIN`, `WORD`, `FIND`, `INTERPRET`, `QUIT`, `ABORT`, `EVALUATE`, `.`, `U.`, `WORDS`, `DUMP`, `.S` |
| fim | `BYE` e `lastword` (o último nome do dicionário do kernel; a extensão continua dali) |

*Licença do CamelForth: GPL v3 (`LICENSE_GPLv3.txt`).*
