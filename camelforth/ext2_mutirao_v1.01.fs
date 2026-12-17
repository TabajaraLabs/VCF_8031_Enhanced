\ ============================================================================
\  Extensao 2 do CamelForth da Placa Mutirao  (slot 2, C000h)  v1.01
\  ESCRITA de arquivos no cartao SD: SAVE, KILL, REC.
\  Continua o dicionario da extensao 1 (usa FSINIT, NEXTCLU, SDRD, SDWRITE...).
\ ============================================================================
\ ---- variaveis ----
\ Variaveis de trabalho. DVAR = 32 bits (2 celulas); VARIABLE = 16 bits.
\ LIMIT  numero do primeiro cluster que NAO existe (clusters validos: 2..LIMIT-1)
\ FATSZ  setores por FAT      CURL  setor de diretorio em exame
\ DLBA/DOFF   setor e deslocamento da entrada ENCONTRADA   FRLBA/FROFF  da 1a entrada livre
\ OCLU   1o cluster do arquivo antigo (se existia)         FC  cluster em uso
\ FLB    setor da FAT em exame    SLB  setor de dados    SVAL  valor a gravar na FAT
\ FIRST  1o cluster do arquivo novo   PCL  ultimo cluster ja ligado   NXT  onde procurar o proximo livre
\ NFATS  numero de FATs   ESZ  bytes por entrada da FAT (2 ou 4)   HAVEF  achou entrada livre?
\ DSTP   fim da busca no diretorio    FOF  deslocamento na FAT   FND  achou cluster livre?
\ PTR    proximo endereco de memoria a gravar   REMN  bytes que faltam   FSZ  tamanho do arquivo
\ RP     ponteiro de gravacao do REC
DVAR LIMIT  DVAR FATSZ  DVAR CURL  DVAR DLBA  DVAR FRLBA  DVAR OCLU
DVAR FC  DVAR FLB  DVAR SLB  DVAR SVAL  DVAR FIRST  DVAR PCL  DVAR NXT
VARIABLE NFATS  VARIABLE ESZ  VARIABLE DOFF  VARIABLE FROFF  VARIABLE HAVEF
VARIABLE DSTP  VARIABLE FOF  VARIABLE FND  VARIABLE PTR  VARIABLE REMN
VARIABLE FSZ  VARIABLE RP
\ ---- aritmetica dupla ----
\ D2/ desloca um numero de 32 bits uma casa para a direita (divide por 2, sem sinal).
: D2/ ( lo hi -- lo hi ) DUP 1 RSHIFT >R 1 AND 15 LSHIFT SWAP 1 RSHIFT OR R> ;
\ DU< compara dois numeros de 32 bits sem sinal (valido para valores abaixo de 2^31, como os clusters).
: DU< ( a b -- f ) DNEGATE D+ NIP 0< ;
\ ---- geometria do volume ----
\ FSINIT2: FSINIT (da extensao 1) mais o que falta para ESCREVER: numero de FATs,
\ tamanho da FAT, quantidade de clusters (LIMIT) e tamanho da entrada da FAT.
: FSINIT2 ( -- )
  FSINIT PSTART D@ SDRD
  SDBUF 16 + C@ NFATS !
  22 W@B ?DUP IF 0 ELSE 36 D@B THEN FATSZ D!
  19 W@B ?DUP IF 0 ELSE 32 D@B THEN
  DATLBA D@ PSTART D@ DNEGATE D+ DNEGATE D+
  SPC @ BEGIN DUP 1 > WHILE 2/ >R D2/ R> REPEAT DROP
  2 0 D+ LIMIT D!
  FAT32 @ IF 4 ELSE 2 THEN ESZ ! ;
\ ---- FAT: localizar, gravar e achar cluster livre ----
\ CLUSEC: dado o numero de um cluster, devolve o deslocamento da entrada dele dentro do
\ setor da FAT e o numero desse setor (da primeira FAT).
: CLUSEC ( lo hi -- off lbalo lbahi )
  FAT32 @ IF
    OVER 127 AND 4 * >R
    DUP 7 RSHIFT SWAP 9 LSHIFT ROT 7 RSHIFT OR SWAP
  ELSE
    DROP DUP 255 AND 2 * >R 8 RSHIFT 0
  THEN
  FATLBA D@ D+ R> ROT ROT ;
\ FATPUT: grava SVAL na entrada da FAT que esta em SDBUF+off. Na FAT32 preserva os 4 bits
\ altos reservados.
: FATPUT ( off -- )
  SDBUF + SVAL @ OVER !
  FAT32 @ IF
    2 + DUP @ 61440 AND SVAL 2 + @ 4095 AND OR SWAP !
  ELSE DROP THEN ;
\ FATSET: faz a entrada do cluster ficar igual a SVAL, em TODAS as copias da FAT.
: FATSET ( lo hi -- )
  CLUSEC FLB D! FOF !
  NFATS @ 0 DO
    FLB D@ SDRD FOF @ FATPUT FLB D@ SDBUF SDWRITE
    FLB D@ FATSZ D@ D+ FLB D!
  LOOP ;
\ FREE?: a entrada da FAT em SDBUF+off esta livre (valor 0)?
: FREE? ( off -- f )
  SDBUF + DUP @ SWAP 2 + @ FAT32 @ IF 4095 AND ELSE DROP 0 THEN OR 0= ;
\ SCANGO/SCAN1/FINDFREE: procuram o primeiro cluster livre a partir de um cluster dado,
\ lendo um setor da FAT por vez. Devolvem -1 -1 se o cartao estiver cheio. (As palavras ficam
\ pequenas de proposito: o IF/BEGIN deste Forth so alcanca ~120 bytes de codigo.)
: SCANGO ( -- f ) FND @ 0= FOF @ 512 < AND FC D@ LIMIT D@ DU< AND ;
: SCAN1 ( -- )
  FOF @ FREE? IF -1 FND ! ELSE ESZ @ FOF +! FC D@ 1 0 D+ FC D! THEN ;
: FINDFREE ( lo hi -- lo hi )
  FC D! 0 FND !
  BEGIN
    FC D@ LIMIT D@ DU< INVERT IF -1 -1 EXIT THEN
    FC D@ CLUSEC FLB D! FOF ! FLB D@ SDRD
    BEGIN SCANGO WHILE SCAN1 REPEAT
    FND @
  UNTIL
  FC D@ ;
\ EOCV: valor de "fim de cadeia" (FFFF na FAT16, 0FFFFFFF na FAT32).
: EOCV ( -- lo hi ) -1 FAT32 @ IF 4095 ELSE 0 THEN ;
\ FREECHAIN: libera uma cadeia inteira de clusters, a partir do primeiro.
: FREECHAIN ( lo hi -- )
  BEGIN
    2DUP LIMIT D@ DU< >R 2DUP 2 0 DU< INVERT R> AND
  WHILE
    2DUP NEXTCLU 2SWAP 0 0 SVAL D! FATSET
  REPEAT
  2DROP ;
\ ---- gravar os dados ----
\ Gravacao dos dados. PUTFULL grava um setor inteiro direto da memoria do usuario;
\ PUTLAST copia o ultimo pedaco (menos de 512 bytes) para SDBUF, completa com zeros e grava;
\ PUTSEC trata um setor; PUTCLU grava os setores de um cluster.
: PUTLAST ( -- )
  SDBUF 512 0 FILL PTR @ SDBUF REMN @ CMOVE
  SLB D@ SDBUF SDWRITE 0 REMN ! ;
: PUTFULL ( -- ) SLB D@ PTR @ SDWRITE -512 REMN +! 512 PTR +! ;
: PUTSEC ( -- )
  REMN @ IF
    REMN @ 512 U< IF PUTLAST ELSE PUTFULL THEN
    SLB D@ 1 0 D+ SLB D!
  THEN ;
: PUTCLU ( lo hi -- ) CLU>LBA SLB D! SPC @ 0 DO PUTSEC LOOP ;
\ LINK1: liga o cluster novo (FC) ao anterior (PCL), ou o guarda em FIRST se for o primeiro.
\ ALLOC1 aloca um cluster (liberando tudo se acabar o espaco), marca fim de cadeia, liga e grava.
\ ALLOCFILE repete ate acabarem os bytes.
: LINK1 ( -- )
  PCL D@ OR IF FC D@ SVAL D! PCL D@ FATSET ELSE FC D@ FIRST D! THEN ;
: ALLOC1 ( -- )
  NXT D@ FINDFREE 2DUP FC D!
  -1 = SWAP -1 = AND IF FIRST D@ FREECHAIN -1 ABORT" SD cheio" THEN
  FC D@ EOCV SVAL D! FATSET
  LINK1 FC D@ PUTCLU
  FC D@ PCL D! FC D@ 1 0 D+ NXT D! ;
: ALLOCFILE ( -- )
  0 0 FIRST D! 0 0 PCL D! 2 0 NXT D!
  BEGIN REMN @ WHILE ALLOC1 REPEAT ;
\ ---- diretorio raiz ----
\ Diretorio raiz. DENT2 examina uma entrada de 32 bytes: guarda a 1a entrada livre e,
\ se o nome for igual a FNAME, guarda a posicao e o 1o cluster do arquivo antigo.
: DENT2 ( a -- )
  DUP C@ 0= OVER C@ 229 = OR IF
    HAVEF @ 0= IF -1 HAVEF ! CURL D@ FRLBA D! DUP SDBUF - FROFF ! THEN
    C@ 0= IF -1 DSTP ! THEN EXIT
  THEN
  DUP 11 + C@ 8 AND IF DROP EXIT THEN
  DUP FNAME 11 SAME? OVER 11 + C@ 16 AND 0= AND IF
    DUP 26 + @ OVER 20 + @ FAT32 @ AND OCLU D!
    DUP SDBUF - DOFF ! CURL D@ DLBA D!
    -1 FOUND ! -1 DSTP !
  THEN DROP ;
\ DSEC2/DIRWALK2: percorrem os setores da raiz (fixa na FAT16, em cadeia na FAT32).
: DSEC2 ( lo hi -- )
  2DUP CURL D! SDRD
  16 0 DO DSTP @ 0= IF I 32 * SDBUF + DENT2 THEN LOOP ;
: DIRWALK2 ( -- )
  0 DSTP !
  FAT32 @ IF
    ROOTC D@
    BEGIN
      2DUP CLU>LBA SPC @ 0 DO
        2DUP I 0 D+ DSEC2 DSTP @ IF LEAVE THEN
      LOOP 2DROP
      DSTP @ IF -1 ELSE NEXTCLU 2DUP EOC? THEN
    UNTIL 2DROP
  ELSE
    ROOTC D@ ROOTSECS @ 0 DO 2DUP DSEC2 1 0 D+ DSTP @ IF LEAVE THEN LOOP 2DROP
  THEN ;
\ FINDDIR: prepara o volume e procura FNAME na raiz. NOME le o nome (8.3) da entrada.
: FINDDIR ( -- ) FSINIT2 0 FOUND ! 0 HAVEF ! DIRWALK2 ;
: NOME ( -- ) BL WORD MK83 FNAME C@ 32 = ABORT" nome?" ;
\ MKENT: monta a entrada de diretorio de 32 bytes. PUTENT grava o setor com ela.
: MKENT ( off -- )
  SDBUF + >R
  FNAME R@ 11 CMOVE R@ 11 + 21 0 FILL
  32 R@ 11 + C!
  33 R@ 16 + ! 33 R@ 18 + ! 33 R@ 24 + !
  FIRST 2 + @ R@ 20 + ! FIRST @ R@ 26 + !
  FSZ @ R> 28 + ! ;
: PUTENT ( lo hi off -- ) >R 2DUP SDRD R> MKENT SDBUF SDWRITE ;
\ KILLENT: libera a cadeia do arquivo encontrado e marca a entrada como apagada (E5).
: KILLENT ( -- )
  OCLU D@ FREECHAIN
  DLBA D@ 2DUP SDRD 229 DOFF @ SDBUF + C! SDBUF SDWRITE ;
\ ---- palavras do usuario ----
\ KILL nome       apaga o arquivo.
\ ( a n ) SAVE nome   grava n bytes da memoria a partir de a. Se o arquivo existir, o novo e
\ gravado inteiro ANTES de o antigo ser liberado.
: KILL ( "nome" -- ) NOME FINDDIR FOUND @ 0= ABORT" sem arquivo" KILLENT ;
: SAVE ( a n "nome" -- )
  NOME REMN ! PTR ! REMN @ FSZ !
  FINDDIR
  FOUND @ 0= IF HAVEF @ 0= ABORT" dir cheio" THEN
  ALLOCFILE
  FOUND @ IF DLBA D@ DOFF @ ELSE FRLBA D@ FROFF @ THEN PUTENT
  FOUND @ IF OCLU D@ FREECHAIN THEN ;
\ REC: guarda o que for digitado (sem executar) num buffer de 8190 bytes em 4000h,
\ ate uma linha com STOP. Deixa ( a n ) na pilha, pronto para o SAVE.
: NOLF ( n -- n )
  DUP IF LNBUF C@ 10 = IF 1- DUP >R LNBUF 1+ LNBUF ROT CMOVE R> THEN THEN ;
: ISSTOP ( n -- f )
  4 <> IF 0 EXIT THEN
  LNBUF C@ UPC 83 = LNBUF 1+ C@ UPC 84 = AND
  LNBUF 2 + C@ UPC 79 = AND LNBUF 3 + C@ UPC 80 = AND ;
: RECLINE ( n -- )
  DUP RP @ + 24574 U> ABORT" buffer cheio"
  DUP >R LNBUF RP @ ROT CMOVE R> RP +!
  13 RP @ C! 10 RP @ 1+ C! 2 RP +! ;
: REC ( -- a n )
  16384 RP !
  BEGIN LNBUF 98 ACCEPT CR NOLF DUP ISSTOP 0= WHILE RECLINE REPEAT
  DROP 16384 RP @ 16384 - ;
