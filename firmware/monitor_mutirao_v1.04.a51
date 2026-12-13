;==============================================================================
;  MONITOR MUTIRAO 8031/S52  -  firmware que mora dentro do AT89S52 (flash 8 KB)
;==============================================================================
;
;  PARA QUE SERVE ESTE PROGRAMA?
;  -----------------------------
;  A placa "Mutirao Homebrew" tem um processador (AT89S52), uma RAM de 32 KB
;  (0000-7FFF) e uma EEPROM de 32 KB (X28C256, 8000-FFFF).  O flash interno do
;  processador guarda ESTE programa, o "monitor".  Quando a placa liga, o monitor:
;
;     1. configura a serial (9600 8N1, cristal de 11,0592 MHz);
;     2. confere/cria a tabela de vetores de interrupcao na EEPROM;
;     3. mostra uma mensagem e espera ~2,5 s por uma tecla;
;     4. se ninguem teclar, entrega o controle ao programa que estiver no "slot de
;        partida" da EEPROM (C000h) - por exemplo o BASIC-52, se voce o tiver
;        carregado por XMODEM; se alguem teclar (ou o slot estiver vazio),
;        mostra o prompt ">" do monitor.
;
;  Do prompt voce pode olhar e mexer na memoria, receber programas pela serial
;  (protocolo XMODEM-CRC), grava-los na EEPROM e executa-los.
;
;  COMO A PLACA FICA ORGANIZADA (mapa de memoria, ja com a modificacao):
;
;     0000-1FFF  flash interno do 89S52  (so codigo; e ESTE monitor)   [EA=1]
;     0000-7FFF  RAM externa 62256       (dados; tambem executavel em 2000-7FFF)
;     8000-FFFF  EEPROM X28C256          (dados E codigo, mesmo endereco)
;                  8000  livre (dados/programas do usuario)
;                  A000  livre
;                  C000  slot de partida (autoboot): BASIC-52 V1.31, CamelForth, jogos...
;                  E000  extensoes/ferramentas
;                  FFC0  tabela dos vetores de interrupcao (64 bytes, 1 pagina)
;
;  COMO LER ESTE FONTE
;  -------------------
;  * Linhas que comecam com ";" sao comentarios.  Quase tudo esta comentado
;    porque a placa e um kit EDUCACIONAL: leia na ordem, de cima para baixo.
;  * "DATA" e "EQU" dao nomes a enderecos/valores; nao geram codigo.
;  * Chamamos sub-rotinas com ACALL/LCALL e voltamos com RET.
;  * "A" e o acumulador, "C" e o flag de vai-um (carry), "DPTR" e o ponteiro de
;    16 bits usado para ler/escrever a memoria externa.
;
;  Convencao: origem -> destino em qualquer comando que copie algo.
;==============================================================================

;==============================================================================
;  REFERENCIA RAPIDA DOS COMANDOS  (terminal a 9600 bps, 8N1, sem controle de fluxo)
;==============================================================================
;  Todos os numeros sao HEXADECIMAIS.  Letras minusculas sao aceitas.
;
;    ?                    ajuda
;    D [ini [fim]]        despeja a memoria em hexa + ASCII (sem argumentos: continua)
;    E end [b1 b2 ...]    grava bytes; so "E end" abre o modo interativo (ENTER pula, "." sai)
;    F ini fim valor      preenche a memoria com um valor
;    M orig dest tam      copia um bloco (origem -> destino; trata sobreposicao)
;    K a b tam            compara dois blocos e lista as diferencas
;    H ini fim b1 [b2..]  procura uma sequencia de bytes (ate 8)
;    U [end [n]]          desmonta n instrucoes (padrao 12) a partir de end
;    A end                monta instrucoes digitadas (uma por linha; "." termina)
;    G end                executa o programa em end (RET volta ao monitor)
;    B [end]              inicia um programa (padrao C000, o "slot de partida")
;    L end                recebe um arquivo por XMODEM-CRC e grava em end:
;                           end < 8000 -> RAM,  end >= 8000 -> EEPROM (com verificacao)
;    W orig dest tam      copia da RAM para a EEPROM (origem -> destino) e verifica
;    S X|C|I              espaco de memoria dos comandos D,E,F,M,K,H:
;                           X = dados externos (padrao), C = codigo, I = RAM interna
;    V [n end]            lista / altera o vetor de interrupcao n (0 INT0, 1 T0, 2 INT1,
;                           3 T1, 4 SERIAL, 5 T2) para saltar a end
;    T                    mostra os 4 compartimentos de 8 KB da EEPROM (8000,A000,C000,E000)
;
;  Exemplo de sessao:
;    >L C000                 (depois: Transferir > XMODEM > Enviar basic52_c000_v1.01.bin)
;    >U C000 8               (desmonta 8 instrucoes do programa recem carregado)
;    >A 2000                 (monta um programa na RAM, linha por linha)
;      2000: MOV A,#41h
;      2002: SJMP 2002h
;      2004: .
;    >G 2000                 (executa)
;
;  O monitor NAO depende do BASIC: qualquer programa ligado em C000 (ou noutro
;  endereco da EEPROM/RAM) pode ser carregado por L e iniciado por B ou G.
;==============================================================================

;------------------------------------------------------------------------------
;  CONSTANTES DA PLACA
;------------------------------------------------------------------------------
BOOT_PADRAO EQU 0C000h      ; programa de partida padrao (qualquer programa carregado ali)
VTAB        EQU 0FFC0h      ; tabela de vetores na EEPROM (ultima pagina de 64 bytes)
EE_INICIO   EQU 8000h       ; primeiro endereco da EEPROM

; Enderecos dos registradores especiais (SFR) que o monitor usa
T2CON_      EQU 0C8h
TL2_        EQU 0CCh
TH2_        EQU 0CDh

;------------------------------------------------------------------------------
;  VARIAVEIS NA RAM INTERNA (128 bytes baixos: acesso direto)
;------------------------------------------------------------------------------
;  Mapa da RAM interna de 256 bytes do 8052:
;     00-07  banco de registradores 0 (R0..R7)
;     08-1F  bancos 1-3 (nao usados)
;     20-2F  area de bits enderecaveis
;     30-3F  variaveis do monitor (abaixo)
;     40-5F  linha digitada (LBUF, 32 bytes)
;     60-7F  PILHA (cresce para cima)
;     80-FF  RAM "alta": so se acessa por enderecamento indireto (@R0/@R1).
;            Usamos como buffer de 128 bytes do XMODEM (XBUF).
;------------------------------------------------------------------------------
A1H         DATA 30h        ; argumento 1 (16 bits): parte alta
A1L         DATA 31h        ;                         parte baixa
A2H         DATA 32h        ; argumento 2
A2L         DATA 33h
A3H         DATA 34h        ; argumento 3
A3L         DATA 35h
NARG        DATA 36h        ; quantos argumentos foram digitados
SPACE       DATA 37h        ; espaco de memoria atual: 0=X(dados) 1=C(codigo) 2=I(RAM interna)
T0          DATA 38h        ; temporarios
T1          DATA 39h
CRCH        DATA 3Ah        ; CRC-16 do XMODEM
CRCL        DATA 3Bh
BLK         DATA 3Ch        ; numero do bloco XMODEM esperado
ERRC        DATA 3Dh        ; contador de tentativas/erros
NBLK        DATA 3Eh        ; blocos recebidos
CMD         DATA 3Fh        ; letra do comando digitado
LBUF        EQU  40h        ; linha de comando (32 bytes: 40h-5Fh)
LBUF_FIM    EQU  5Fh
XBUF        EQU  80h        ; buffer de 128 bytes na RAM alta
CATFREE     BIT  7Fh        ; 1 = usuario liberou a gravacao em FF80-FFFF (P FF80 0)
CATOK       BIT  7Eh        ; 1 = gravacao interna do proprio monitor (catalogo/vetores)
BUZZ        BIT  0B5h       ; P3.5 (T1, conector CN1): buzzer opcional

; Caracteres de controle
CR          EQU 0Dh
LF          EQU 0Ah
BS          EQU 08h
ESC_        EQU 1Bh
SOH         EQU 01h         ; XMODEM: inicio de bloco
EOT         EQU 04h         ; XMODEM: fim de transmissao
ACK         EQU 06h
NAK         EQU 15h
CAN         EQU 18h

;==============================================================================
;  VETORES DO PROCESSADOR  (enderecos fixos definidos pela Intel)
;==============================================================================
;  Quando o 8051 e resetado ele comeca a executar no endereco 0000h.  Quando
;  ocorre uma interrupcao ele salta para um endereco fixo (0003h, 000Bh, 0013h,
;  001Bh, 0023h, 002Bh), cada um com apenas 8 bytes de espaco.
;
;  Como o flash e ESTE monitor, mas queremos que qualquer programa carregado
;  (BASIC, Forth, um jogo...) trate as interrupcoes, cada vetor aqui so faz um LJMP para uma
;  "tabela de vetores" gravada na EEPROM (VTAB).  Cada entrada da tabela tem
;  8 bytes e normalmente contem um LJMP para o tratador do programa do slot C000.  O usuario
;  pode trocar o destino com o comando "V".
;==============================================================================
            ORG 0000h
            LJMP INICIO             ; RESET
            ORG 0003h
            LJMP INT0_STUB          ; INT0   (INT externa 0; repassa ao programa ou ao depurador)
            ORG 000Bh
            LJMP VTAB+1*8           ; TIMER0
            ORG 0013h
            LJMP VTAB+2*8           ; INT1   (INT externa 1)
            ORG 001Bh
            LJMP VTAB+3*8           ; TIMER1
            ORG 0023h
            LJMP VTAB+4*8           ; SERIAL
            ORG 002Bh
            LJMP VTAB+5*8           ; TIMER2 (so existe no 8052)

            ORG 0030h
;==============================================================================
;  INICIO  -  o que acontece depois do reset
;==============================================================================
INICIO:     MOV  SP,#5Fh            ; pilha comeca em 60h (o 1o PUSH escreve em 60h)
            MOV  PSW,#0             ; banco de registradores 0
            MOV  IE,#0              ; interrupcoes desligadas ate alguem ligar
            ; ---- serial: timer 1 no modo 2 (recarga automatica) gera o baud rate
            ;      baud = fosc / (384 * (256 - TH1))  =  11059200/(384*3) = 9600
            MOV  TMOD,#20h          ; timer 1 modo 2, 8 bits com recarga
            MOV  TH1,#0FDh          ; 256-3 = 253 = 0FDh
            MOV  TL1,#0FDh
            MOV  TCON,#40h          ; liga o timer 1 (TR1)
            MOV  SCON,#52h          ; modo 1 (8N1), REN=1, TI=1 (pronto p/ transmitir)
            CLR  CATFREE            ; area FF80-FFFF volta a ficar protegida
            CLR  CATOK
            CLR  BUZZ               ; buzzer (P3.5) em repouso: nivel baixo
            MOV  SPACE,#0           ; espaco inicial: memoria externa de dados
            MOV  SFLAG,#0           ; depurador desligado
            MOV  BPH,#0             ; nenhum breakpoint armado
            MOV  RPCH,#0
            MOV  RPCL,#0
            MOV  RSP,#5Fh           ; pilha inicial do programa depurado
            MOV  A1H,#0
            MOV  A1L,#0
            CALL  VTINIT            ; garante a tabela de vetores na EEPROM

            MOV  DPTR,#MSG_BANNER
            CALL  PRS
            ; ---- opcionais (RTC, LCD) e menu de slots
            CALL  OPCOES
            CALL  MENU              ; C=0: A = slot a iniciar / C=1: entra no monitor
            JC   MONITOR
            CALL  SLOTBASE          ; DPTR = endereco do slot
            SJMP BOOT1
BOOT:       CALL  DEFSLOT           ; sem argumento: slot de partida padrao
            CALL  SLOTBASE
BOOT1:      CLR  A
            MOVC A,@A+DPTR          ; le o primeiro byte do programa
            CPL  A                  ; EEPROM virgem le FFh -> CPL da 00h
            JZ   SEM_PROG
            PUSH DPL                ; empilha o endereco e "volta" para ele
            PUSH DPH
            MOV  DPTR,#MSG_BOOT
            CALL  PRS
            RET
SEM_PROG:   MOV  DPTR,#MSG_SEMPRG
            CALL  PRS

;==============================================================================
;  LACO PRINCIPAL DO MONITOR
;==============================================================================
MONITOR:    MOV  SP,#5Fh
            MOV  DPTR,#MSG_MON
            CALL  PRS
MON1:       MOV  SP,#5Fh            ; sempre recomeca com a pilha limpa
            CALL  CRLF
            MOV  A,#'>'
            CALL  PUTC
            CALL  GETLINE           ; le uma linha em LBUF
            MOV  R0,#LBUF
            CALL  SKIPSP            ; A = primeiro caractere util
            JZ   MON1               ; linha vazia
            INC  R0
            MOV  CMD,A
            CALL  GETARGS           ; le ate 3 numeros hexa
            CALL  DISPATCH          ; chama o comando
            SJMP MON1

;------------------------------------------------------------------------------
;  DISPATCH: procura a letra CMD na tabela CMDTAB e salta para o tratador.
;  A tabela e uma lista de 3 bytes: letra, endereco (alto, baixo).
;  O truque: empilhamos o endereco do tratador e damos RET; o RET "volta"
;  para o tratador.  Quando o tratador terminar com seu proprio RET, volta
;  para quem chamou DISPATCH.
;------------------------------------------------------------------------------
DISPATCH:   MOV  DPTR,#CMDTAB
DSP1:       CLR  A
            MOVC A,@A+DPTR          ; letra da entrada
            JZ   CMD_ERRO           ; 0 = fim da tabela
            XRL  A,CMD
            JZ   DSP2
            INC  DPTR
            INC  DPTR
            INC  DPTR
            SJMP DSP1
DSP2:       INC  DPTR
            CLR  A
            MOVC A,@A+DPTR          ; byte alto do endereco
            MOV  B,A
            INC  DPTR
            CLR  A
            MOVC A,@A+DPTR          ; byte baixo
            PUSH ACC                ; RET tira primeiro o ALTO, entao empilha BAIXO antes
            PUSH B
            RET

CMD_ERRO:   CALL  CRLF
            MOV  A,#'?'
            JMP  PUTC

CMDTAB:     DB 'D'
            DW CMD_D
            DB 'E'
            DW CMD_E
            DB 'F'
            DW CMD_F
            DB 'M'
            DW CMD_M
            DB 'K'
            DW CMD_K
            DB 'H'
            DW CMD_H
            DB 'G'
            DW CMD_G
            DB 'S'
            DW CMD_S
            DB 'L'
            DW CMD_L
            DB 'W'
            DW CMD_W
            DB 'V'
            DW CMD_V
            DB 'T'
            DW CMD_T
            DB 'U'
            DW CMD_U
            DB 'A'
            DW CMD_A
            DB 'B'
            DW CMD_B
            DB 'P'
            DW CMD_P
            DB 'C'
            DW CMD_C
            DB 'I'
            DW CMD_I
            DB 'X'
            DW CMD_X
            DB 'Q'
            DW CMD_Q
            DB 'Z'
            DW CMD_Z
            DB 'R'
            DW CMD_R
            DB 'N'
            DW CMD_N
            DB 'O'
            DW CMD_O
            DB 'Y'
            DW CMD_Y
            DB 'J'
            DW CMD_J
            DB '@'
            DW CMD_AT
            DB '?'
            DW CMD_AJUDA
            DB 0

;==============================================================================
;  ENTRADA E SAIDA PELA SERIAL
;==============================================================================
; PUTC: envia o caractere em A.  Espera o fim da transmissao anterior (TI=1).
PUTC:       JNB  TI,$               ; "$" = este mesmo endereco: espera TI=1
            CLR  TI
            MOV  SBUF,A
            CJNE A,#07h,PUTC9       ; BEL (07h): apita o buzzer opcional, se houver
            PUSH 06h
            PUSH 07h
            MOV  R7,#200            ; 200 meios-periodos de ~0,5 ms = tom de 1 kHz por 100 ms
BEL1:       CPL  BUZZ
            MOV  R6,#230
            DJNZ R6,$
            DJNZ R7,BEL1
            CLR  BUZZ               ; termina em nivel baixo (sem corrente no buzzer)
            POP  07h
            POP  06h
            MOV  A,#07h
PUTC9:      RET

; GETC: espera um caractere e o devolve em A.
GETC:       JNB  RI,$
            CLR  RI
            MOV  A,SBUF
            RET

; GETCT: espera um caractere por ~1,1 s.
;        Retorna C=0 e A=caractere, ou C=1 se estourou o tempo.
;        Tres lacos DJNZ aninhados formam um atraso:
;        65536 voltas x 4 ciclos x 4 = ~1,05 M ciclos = ~1,14 s a 11,0592 MHz.
GETCT:      MOV  R5,#4
GCT1:       MOV  R6,#0
GCT2:       MOV  R7,#0
GCT3:       JBC  RI,GCT4            ; se RI=1: zera RI e vai ler
            DJNZ R7,GCT3
            DJNZ R6,GCT2
            DJNZ R5,GCT1
            SETB C
            RET
GCT4:       MOV  A,SBUF
            CLR  C
            RET

; CRLF: vai para o comeco da proxima linha
CRLF:       MOV  A,#CR
            CALL  PUTC
            MOV  A,#LF
            JMP  PUTC

; PRS: imprime a string (terminada em 0) que esta na memoria de CODIGO em DPTR
PRS:        CLR  A
            MOVC A,@A+DPTR
            JZ   PRS9
            CALL  PUTC
            INC  DPTR
            SJMP PRS
PRS9:       RET

; PNIB: imprime o nibble baixo de A como um digito hexadecimal (0-9,A-F).
;       Truque: ADD #90h; DA A; ADDC #40h; DA A  converte 0..15 em '0'..'F'.
PNIB:       ANL  A,#0Fh
            ADD  A,#90h
            DA   A
            ADDC A,#40h
            DA   A
            JMP  PUTC

; PHEX: imprime o byte A em 2 digitos hexadecimais
PHEX:       PUSH ACC
            SWAP A
            CALL  PNIB
            POP  ACC
            JMP  PNIB

; PHEXW: imprime DPTR em 4 digitos hexadecimais
PHEXW:      MOV  A,DPH
            CALL  PHEX
            MOV  A,DPL
            JMP  PHEX

; PSPC: imprime um espaco
PSPC:       MOV  A,#' '
            JMP  PUTC

;==============================================================================
;  LEITURA DE UMA LINHA  (GETLINE)
;==============================================================================
;  Le caracteres ate CR.  BackSpace/DEL apaga o ultimo; ESC cancela a linha.
;  Letras minusculas viram maiusculas.  A linha fica em LBUF terminada em 0.
GETLINE:    MOV  R0,#LBUF
GL1:        CALL  GETC
            CJNE A,#CR,GL2
            SJMP GL9
GL2:        CJNE A,#LF,GL3
            SJMP GL9
GL3:        CJNE A,#BS,GL4
            SJMP GL5
GL4:        CJNE A,#7Fh,GL6
GL5:        CJNE R0,#LBUF,GL5A      ; ja esta no comeco? ignora
            SJMP GL1
GL5A:       DEC  R0
            MOV  DPTR,#MSG_APAGA    ; "BS espaco BS" apaga o caractere na tela
            CALL  PRS
            SJMP GL1
GL6:        CJNE A,#ESC_,GL7
            MOV  A,#'\'
            CALL  PUTC
            CALL  CRLF
            SJMP GETLINE
GL7:        CJNE A,#' ',GL7A
GL7A:       JC   GL1                ; ignora outros caracteres de controle (< 20h)
            CJNE R0,#LBUF_FIM,GL8   ; linha cheia? ignora
            SJMP GL1
GL8:        CLR  C                  ; converte a-z em A-Z
            SUBB A,#'a'
            JC   GL8B               ; antes de 'a'
            CJNE A,#26,GL8A
GL8A:       JNC  GL8B               ; depois de 'z'
            ADD  A,#'A'
            SJMP GL8C
GL8B:       ADD  A,#'a'             ; desfaz a subtracao
GL8C:       MOV  @R0,A
            INC  R0
            CALL  PUTC              ; eco
            SJMP GL1
GL9:        MOV  @R0,#0             ; termina a string
            RET

;==============================================================================
;  ANALISE DA LINHA  (SKIPSP, HEXVAL, GETNUM, GETARGS)
;==============================================================================
; SKIPSP: R0 aponta a linha.  Pula espacos e virgulas.  Devolve A = proximo
;         caractere (0 = fim da linha), R0 apontando para ele.
SKIPSP:     MOV  A,@R0
            CJNE A,#' ',SK1
            INC  R0
            SJMP SKIPSP
SK1:        CJNE A,#',',SK2
            INC  R0
            SJMP SKIPSP
SK2:        RET

; HEXVAL: converte o caractere ASCII em A para 0..15.  C=1 se nao for hexa.
HEXVAL:     CLR  C
            SUBB A,#'0'
            JC   HV_RUIM
            CJNE A,#10,HV1
HV1:        JC   HV_BOM             ; 0..9
            SUBB A,#7               ; 'A' (17) vira 10   (C=0 aqui)
            CJNE A,#10,HV2
HV2:        JC   HV_RUIM            ; entre '9' e 'A'
            CJNE A,#16,HV3
HV3:        JNC  HV_RUIM            ; depois de 'F'
HV_BOM:     CLR  C
            RET
HV_RUIM:    SETB C
            RET

; GETNUM: le um numero hexadecimal da linha (R0).  Devolve DPTR = valor.
;         C=1 se nao havia numero.
GETNUM:     CALL  SKIPSP
            MOV  DPTR,#0
            MOV  R2,#0              ; quantos digitos
GN1:        MOV  A,@R0
            CALL  HEXVAL
            JC   GN9
            MOV  R3,A               ; guarda o digito
            MOV  R6,#4              ; DPTR = DPTR * 16  (4 deslocamentos a esquerda)
GN2:        MOV  A,DPL
            CLR  C
            RLC  A
            MOV  DPL,A
            MOV  A,DPH
            RLC  A
            MOV  DPH,A
            DJNZ R6,GN2
            MOV  A,DPL
            ORL  A,R3               ; coloca o digito nos 4 bits baixos
            MOV  DPL,A
            INC  R0
            INC  R2
            SJMP GN1
GN9:        MOV  A,R2               ; C = 1 se R2 = 0
            ADD  A,#0FFh            ; R2>=1 -> C=1
            CPL  C
            RET

; GETARGS: le ate 3 numeros e os guarda em A1, A2, A3 (alto, baixo).
;          NARG = quantos vieram.  Argumentos ausentes ficam como estavam.
GETARGS:    MOV  NARG,#0
            MOV  R1,#A1H
GA1:        CALL  GETNUM
            JC   GA9
            MOV  A,DPH
            MOV  @R1,A
            INC  R1
            MOV  A,DPL
            MOV  @R1,A
            INC  R1
            INC  NARG
            CJNE R1,#36h,GA1        ; 3 argumentos no maximo (30h..35h)
GA9:        RET

;==============================================================================
;  ACESSO A MEMORIA  (RDB / WRB)  -  respeitam o "espaco" escolhido com S
;==============================================================================
;  O 8051 tem varios espacos de endereco independentes:
;     X = memoria externa de DADOS   (instrucoes MOVX)  -> RAM e EEPROM
;     C = memoria de CODIGO          (instrucao  MOVC)  -> flash interno + externa
;     I = RAM interna                (acesso indireto @R1)
;  Todos os comandos de memoria usam estas duas rotinas, por isso funcionam
;  em qualquer espaco.
;
; RDB: le em A o byte do endereco DPTR.  Altera: A, R1.
RDB:        MOV  A,SPACE
            JZ   RDB_X
            DEC  A
            JZ   RDB_C
            MOV  R1,DPL             ; espaco I
            MOV  A,@R1
            RET
RDB_X:      MOVX A,@DPTR
            RET
RDB_C:      CLR  A
            MOVC A,@A+DPTR
            RET

; WRB: escreve A no endereco DPTR.  C=1 se nao for possivel (codigo e so-leitura).
;      No espaco X, enderecos >= 8000h sao a EEPROM e exigem gravacao especial.
WRB:        MOV  B,A
            MOV  A,SPACE
            JZ   WRB_X
            DEC  A
            JZ   WRB_C
            MOV  R1,DPL             ; espaco I
            MOV  @R1,B
            CLR  C
            RET
WRB_C:      SETB C
            RET
WRB_X:      MOV  A,DPH
            JB   ACC.7,WRB_EE       ; DPH >= 80h -> EEPROM
            MOV  A,B
            MOVX @DPTR,A
            CLR  C
            RET
WRB_EE:     MOV  R1,#XBUF
            MOV  A,B
            MOV  @R1,A
            MOV  R0,#XBUF
            MOV  R7,#1
            JMP  EEPROG

;==============================================================================
;  GRAVACAO NA EEPROM  X28C256  (EEPROG)
;==============================================================================
;  Uma EEPROM nao se escreve como uma RAM:
;   * Ela aceita "paginas" de ate 64 bytes (pagina = enderecos com os mesmos
;     bits A15..A6).  Voce escreve os bytes seguidos, cada um no maximo 100 us
;     depois do anterior; depois disso a EEPROM grava tudo sozinha (~10 ms).
;   * Durante a gravacao a leitura devolve o bit 7 INVERTIDO do ultimo byte
;     escrito ("DATA polling").  Quando o bit 7 volta ao normal, terminou.
;   * Por isso o programa que grava NAO PODE estar rodando da EEPROM: aqui roda
;     do flash interno.
;
;  Entrada: DPTR = destino, R0 = origem (RAM interna), R7 = quantidade (1..255)
;  Saida:   C=0 ok (DPTR e R0 avancados) / C=1 erro (nao gravou ou verificacao falhou)
EEPROG:     MOV  A,R7
            JZ   EP_OK
            CALL PCHECK             ; slot protegido? (comando P)
            JC   EP_PROT
            ; n = 64 - (DPL AND 3Fh)  = bytes que cabem ate o fim da pagina
            MOV  A,DPL
            ANL  A,#3Fh
            MOV  R2,A
            MOV  A,#40h
            CLR  C
            SUBB A,R2
            MOV  R2,A               ; R2 = espaco na pagina
            CLR  C
            SUBB A,R7
            JC   EP_N               ; espaco < restante -> usa R2
            MOV  A,R7
            MOV  R2,A               ; senao usa so o que falta
EP_N:       MOV  A,R7               ; restante = restante - R2
            CLR  C
            SUBB A,R2
            MOV  R7,A
            PUSH DPH                ; guarda inicio para a verificacao
            PUSH DPL
            PUSH 00h                ; R0
            MOV  A,R2
            MOV  R3,A
EP_W:       MOV  A,@R0
            MOVX @DPTR,A            ; cada MOVX @DPTR e um byte da pagina
            MOV  R5,A
            INC  R0
            DJNZ R3,EP_NX
            SJMP EP_P               ; ultimo byte: nao avanca DPTR
EP_NX:      INC  DPTR
            SJMP EP_W
            ; ---- DATA polling: espera o bit 7 voltar ao valor gravado
EP_P:       MOV  R3,#80             ; espera >100 us (tBLC): so entao a EEPROM
EP_E1:      DJNZ R3,EP_E1           ; comeca a gravar e o DATA polling vale
            MOV  R3,#0
            MOV  R4,#20             ; limite ~ 20*256*8 ciclos (~45 ms)
EP_PL:      MOVX A,@DPTR
            XRL  A,R5
            JNB  ACC.7,EP_PD
            DJNZ R3,EP_PL
            DJNZ R4,EP_PL
            SETB F0                 ; estourou o tempo
            SJMP EP_V
EP_PD:      CLR  F0
            ; ---- verificacao: le de volta e compara
EP_V:       POP  00h                ; R0 inicial
            POP  DPL
            POP  DPH
            JB   F0,EP_ERR
            MOV  A,R2
            MOV  R3,A
EP_VL:      MOVX A,@DPTR
            XRL  A,@R0
            JNZ  EP_ERR
            INC  DPTR
            INC  R0
            DJNZ R3,EP_VL
            SJMP EEPROG             ; proxima pagina (ou fim)
EP_ERR:     SETB C
EP_PROT:    RET
EP_OK:      CLR  C
            RET

;==============================================================================
;  TABELA DE VETORES DE INTERRUPCAO NA EEPROM
;==============================================================================
;  Cada vetor tem 8 bytes:  02 hh ll  (LJMP hhll)  + 5 bytes sem uso.
;  Convencao padrao: cada vetor salta para o mesmo offset do slot C000 (C003h,
;  C00Bh...), como faz um programa ligado em C000h com seus vetores no inicio.
;  Qualquer programa pode usar outros destinos trocando-os com o comando V.
;  VTINIT so cria a tabela se o primeiro byte nao for 02h (LJMP).
VTINIT:     MOV  DPTR,#VTAB
            MOVX A,@DPTR
            CJNE A,#02h,VTI1
            RET                     ; ja existe
VTI1:       MOV  R0,#XBUF           ; monta a pagina de 64 bytes em XBUF
            MOV  R3,#64
            MOV  A,#0FFh
VTI2:       MOV  @R0,A
            INC  R0
            DJNZ R3,VTI2
            MOV  R0,#XBUF
            MOV  R2,#6              ; 6 vetores
            MOV  R4,#03h            ; offsets 03,0B,13,1B,23,2B
VTI3:       MOV  @R0,#02h           ; opcode do LJMP
            INC  R0
            MOV  @R0,#HIGH BOOT_PADRAO
            INC  R0
            MOV  A,R4
            MOV  @R0,A
            INC  R0
            MOV  A,R0               ; avanca 5 bytes (completa as 8 posicoes)
            ADD  A,#5
            MOV  R0,A
            MOV  A,R4
            ADD  A,#8
            MOV  R4,A
            DJNZ R2,VTI3
            MOV  DPTR,#VTAB
            MOV  R0,#XBUF
            MOV  R7,#64
            CALL  EEPROGI
            JNC  VTI9
            MOV  DPTR,#MSG_VTERR    ; EEPROM nao grava (ausente? protegida?)
            CALL  PRS
VTI9:       RET

;==============================================================================
;  COMANDOS  (uma letra cada)
;==============================================================================
;  Os comandos sao chamados por DISPATCH depois de GETARGS.  Os numeros
;  digitados estao em A1, A2, A3 e NARG diz quantos foram.

; ---- ? : ajuda ---------------------------------------------------------------
; ---- ? [letra] : ajuda.  Sem letra: resumo (na flash).  Com letra: procura o
;      registro da letra no arquivo AJUDA gravado na EEPROM em B800-BFFF.
;      Formato do arquivo: [letra][texto ASCII][00] ... ; o fim e o primeiro FFh.
HELPBASE    EQU  0B800h
CMD_AJUDA:  MOV  R0,#LBUF
            CALL SKIPSP
            INC  R0
            CALL SKIPSP             ; A = letra depois do "?"
            MOV  R2,A
            CLR  C
            SUBB A,#40h             ; abaixo de "@": nao e letra de comando
            JC   AJ_RES
            MOV  DPTR,#HELPBASE
AJ1:        MOVX A,@DPTR
            CJNE A,#0FFh,AJ2        ; FFh = fim do arquivo (ou arquivo nao gravado)
            SJMP AJ_NAO
AJ2:        XRL  A,R2
            JZ   AJ5                ; achou o registro da letra
AJ3:        INC  DPTR               ; pula ate o 00 que fecha este registro
            MOVX A,@DPTR
            JNZ  AJ3
            INC  DPTR
            MOV  A,DPH
            CJNE A,#0C0h,AJ1        ; chegou em C000: acabou a area de ajuda
AJ_NAO:     MOV  DPTR,#MSG_SEMAJ
            JMP  PRS
AJ5:        CALL CRLF
AJ6:        INC  DPTR
            MOVX A,@DPTR
            JZ   AJ9
            CALL PUTC
            SJMP AJ6
AJ9:        RET
AJ_RES:     MOV  DPTR,#MSG_AJUDA
            JMP  PRS

; ---- S [X|C|I] : escolhe o espaco de memoria ----------------------------------
;      (aqui lemos a letra direto da linha, nao um numero)
CMD_S:      MOV  R0,#LBUF
            CALL  SKIPSP
            INC  R0
            CALL  SKIPSP            ; A = letra depois do "S"
            CJNE A,#'X',S1
            MOV  SPACE,#0
            SJMP S9
S1:         CJNE A,#'C',S2
            MOV  SPACE,#1
            SJMP S9
S2:         CJNE A,#'I',S3
            MOV  SPACE,#2
            SJMP S9
S3:         JMP  CMD_ERRO
S9:         MOV  DPTR,#MSG_ESPACO
            CALL  PRS
            MOV  A,SPACE
            ADD  A,#'0'
            JMP  PUTC

; ---- D [ini [fim]] : despeja memoria (hex + ASCII) ----------------------------
CMD_D:      MOV  A,NARG
            JNZ  D0
            ; sem argumentos: continua do ultimo endereco, 8 linhas
            MOV  A,A1L
            ADD  A,#80h
            MOV  A2L,A
            MOV  A,A1H
            ADDC A,#0
            MOV  A2H,A
            SJMP D1
D0:         CJNE A,#2,D0A
            SJMP D1
D0A:        MOV  A,A1L              ; so o inicio: 8 linhas (128 bytes)
            ADD  A,#7Fh
            MOV  A2L,A
            MOV  A,A1H
            ADDC A,#0
            MOV  A2H,A
D1:         CALL  CRLF
            MOV  DPH,A1H
            MOV  DPL,A1L
            CALL  PHEXW             ; endereco da linha
            MOV  A,#':'
            CALL  PUTC
            MOV  R2,#16
            MOV  R0,#XBUF           ; guarda os 16 bytes para a coluna ASCII
D2:         CALL  PSPC              ; (PSPC destroi A, entao vem antes de ler)
            MOV  DPH,A1H
            MOV  DPL,A1L
            CALL  RDB
            MOV  @R0,A
            INC  R0
            CALL  PHEX
            INC  A1L
            MOV  A,A1L
            JNZ  D3
            INC  A1H
D3:         DJNZ R2,D2
            CALL  PSPC
            MOV  A,#'|'
            CALL  PUTC
            MOV  R0,#XBUF
            MOV  R2,#16
D4:         MOV  A,@R0
            INC  R0
            CJNE A,#20h,D4A
D4A:        JC   D4B                ; < 20h -> '.'
            CJNE A,#7Fh,D4C
D4C:        JC   D4D                ; 20h..7Eh imprimivel
D4B:        MOV  A,#'.'
D4D:        CALL  PUTC
            DJNZ R2,D4
            MOV  A,#'|'
            CALL  PUTC
            ; terminou? (A1 > A2)
            MOV  A,A2L
            CLR  C
            SUBB A,A1L
            MOV  A,A2H
            SUBB A,A1H
            JNC  D1                 ; fim >= proximo -> mais uma linha
            RET

; ---- E addr [bytes...] : edita (grava) bytes -----------------------------------
;      Com bytes na linha: grava-os em sequencia.  Sem bytes: modo interativo
;      (mostra o byte atual; digite o novo valor, ENTER pula, "." sai).
CMD_E:      MOV  A,NARG
            JZ   E_ERRO
            CJNE A,#1,E_LISTA
            SJMP E_INTER
E_ERRO:     JMP  CMD_ERRO
            ; ---- bytes na linha: o 2o numero ja foi lido (A2L), o 3o em A3L
E_LISTA:    MOV  A,A2L
            CALL  E_GRAVA
            JC   E_ERR2
            MOV  A,NARG
            CJNE A,#3,E_MAIS
            MOV  A,A3L
            CALL  E_GRAVA
            JC   E_ERR2
E_MAIS:     CALL  GETNUM
            JC   E_FIM
            MOV  A,DPL
            CALL  E_GRAVA
            JNC  E_MAIS
E_ERR2:     MOV  DPTR,#MSG_ERRGRV
            JMP  PRS
E_FIM:      RET
; E_GRAVA: grava A em (A1) e avanca A1
E_GRAVA:    MOV  DPH,A1H
            MOV  DPL,A1L
            CALL  WRB
            JC   EG9
            INC  A1L
            MOV  A,A1L
            JNZ  EG8
            INC  A1H
EG8:        CLR  C
EG9:        RET
            ; ---- modo interativo
E_INTER:    CALL  CRLF
            MOV  DPH,A1H
            MOV  DPL,A1L
            CALL  PHEXW
            MOV  A,#':'
            CALL  PUTC
            CALL  PSPC
            MOV  DPH,A1H
            MOV  DPL,A1L
            CALL  RDB
            CALL  PHEX
            MOV  A,#'-'
            CALL  PUTC
            CALL  GETLINE
            MOV  R0,#LBUF
            CALL  SKIPSP
            JZ   EI_PULA            ; so ENTER: proximo
            CJNE A,#'.',EI_NUM
            RET                     ; "." sai
EI_NUM:     CALL  GETNUM
            JC   EI_PULA
            MOV  A,DPL
            CALL  E_GRAVA
            JNC  E_INTER
            SJMP E_ERR2
EI_PULA:    INC  A1L
            MOV  A,A1L
            JNZ  E_INTER
            INC  A1H
            SJMP E_INTER

; ---- F ini fim valor : preenche a memoria -------------------------------------
CMD_F:      MOV  A,NARG
            CJNE A,#3,F_ERRO
F1:         MOV  DPH,A1H
            MOV  DPL,A1L
            MOV  A,A3L
            CALL  WRB
            JC   F_ERR2
            MOV  A,A2L              ; chegou no fim?  (A1 == A2)
            CJNE A,A1L,F2
            MOV  A,A2H
            CJNE A,A1H,F2
            RET
F2:         INC  A1L
            MOV  A,A1L
            JNZ  F1
            INC  A1H
            SJMP F1
F_ERRO:     JMP  CMD_ERRO
F_ERR2:     MOV  DPTR,#MSG_ERRGRV
            JMP  PRS

; ---- M origem destino tamanho : copia um bloco (origem -> destino) -------------
;      Se os blocos se sobrepoem com destino > origem, copia de tras para frente.
CMD_M:      MOV  A,NARG
            CJNE A,#3,F_ERRO
            MOV  A,A3H              ; tamanho zero? nada a fazer
            ORL  A,A3L
            JZ   M9
            ; destino > origem?  (A2 > A1)  -> copia ao contrario
            MOV  A,A1L
            CLR  C
            SUBB A,A2L
            MOV  A,A1H
            SUBB A,A2H
            JNC  M_FRENTE           ; origem >= destino -> pode ir para frente
            ; avanca A1 e A2 para o ultimo byte (ini + tam - 1)
            MOV  A,A1L
            ADD  A,A3L
            MOV  A1L,A
            MOV  A,A1H
            ADDC A,A3H
            MOV  A1H,A
            MOV  A,A2L
            ADD  A,A3L
            MOV  A2L,A
            MOV  A,A2H
            ADDC A,A3H
            MOV  A2H,A
M_TRAS:     CALL  DEC_A1
            CALL  DEC_A2
            CALL  M_BYTE
            JC   F_ERR2
            CALL  DEC_A3
            MOV  A,A3H
            ORL  A,A3L
            JNZ  M_TRAS
M9:         RET
M_FRENTE:   CALL  M_BYTE
            JC   F_ERR2
            INC  A1L
            MOV  A,A1L
            JNZ  M1
            INC  A1H
M1:         INC  A2L
            MOV  A,A2L
            JNZ  M2
            INC  A2H
M2:         CALL  DEC_A3
            MOV  A,A3H
            ORL  A,A3L
            JNZ  M_FRENTE
            RET
; M_BYTE: copia o byte de (A1) para (A2).  C=1 se falhar a escrita.
M_BYTE:     MOV  DPH,A1H
            MOV  DPL,A1L
            CALL  RDB
            PUSH ACC
            MOV  DPH,A2H
            MOV  DPL,A2L
            POP  ACC
            JMP  WRB
DEC_A1:     DEC  A1L
            MOV  A,A1L
            CJNE A,#0FFh,DA1
            DEC  A1H
DA1:        RET
DEC_A2:     DEC  A2L
            MOV  A,A2L
            CJNE A,#0FFh,DA2
            DEC  A2H
DA2:        RET
DEC_A3:     DEC  A3L
            MOV  A,A3L
            CJNE A,#0FFh,DA3
            DEC  A3H
DA3:        RET

; ---- K end1 end2 tamanho : compara dois blocos e mostra as diferencas --------
CMD_K:      MOV  A,NARG
            CJNE A,#3,K_ERRO
            MOV  R4,#0              ; diferencas mostradas (maximo 16)
K1:         MOV  A,A3H
            ORL  A,A3L
            JZ   K_FIM
            MOV  DPH,A1H
            MOV  DPL,A1L
            CALL  RDB
            MOV  R3,A
            MOV  DPH,A2H
            MOV  DPL,A2L
            CALL  RDB
            XRL  A,R3
            JZ   K2
            CALL  CRLF
            MOV  DPH,A1H
            MOV  DPL,A1L
            CALL  PHEXW
            CALL  PSPC
            MOV  A,R3
            CALL  PHEX
            CALL  PSPC
            MOV  DPH,A2H
            MOV  DPL,A2L
            CALL  RDB
            CALL  PHEX
            INC  R4
            CJNE R4,#16,K2
            RET
K2:         INC  A1L
            MOV  A,A1L
            JNZ  K3
            INC  A1H
K3:         INC  A2L
            MOV  A,A2L
            JNZ  K4
            INC  A2H
K4:         CALL  DEC_A3
            SJMP K1
K_FIM:      MOV  A,R4
            JNZ  K9
            MOV  DPTR,#MSG_IGUAIS
            JMP  PRS
K9:         RET
K_ERRO:     JMP  CMD_ERRO

; ---- H ini fim byte [byte...] : procura uma sequencia de bytes ----------------
CMD_H:      MOV  A,NARG
            CJNE A,#3,H_ERRO
            MOV  R0,#XBUF           ; padrao em XBUF (o 1o byte veio em A3L)
            MOV  A,A3L
            MOV  @R0,A
            INC  R0
            MOV  R4,#1              ; R4 = tamanho do padrao
H0:         CALL  GETNUM
            JC   H1
            MOV  A,DPL
            MOV  @R0,A
            INC  R0
            INC  R4
            CJNE R4,#8,H0
H1:         ; percorre ini..fim comparando
H2:         MOV  R0,#XBUF
            MOV  A,R4
            MOV  R3,A
            MOV  A,A1H              ; DPTR local para varrer sem perder A1
            MOV  R5,A
            MOV  A,A1L
            MOV  R6,A
H3:         MOV  DPH,R5
            MOV  DPL,R6
            CALL  RDB
            XRL  A,@R0
            JNZ  H5
            INC  R0
            INC  R6
            MOV  A,R6
            JNZ  H4
            INC  R5
H4:         DJNZ R3,H3
            ; achou: imprime A1
            CALL  CRLF
            MOV  DPH,A1H
            MOV  DPL,A1L
            CALL  PHEXW
H5:         MOV  A,A2L              ; fim?
            CJNE A,A1L,H6
            MOV  A,A2H
            CJNE A,A1H,H6
            RET
H6:         INC  A1L
            MOV  A,A1L
            JNZ  H2
            INC  A1H
            SJMP H2
H_ERRO:     JMP  CMD_ERRO

; ---- G addr : executa o programa em addr ---------------------------------------
;      O programa pode terminar com RET para voltar ao monitor.
CMD_G:      MOV  A,NARG
            JNZ  G1
            JMP  CONTINUA           ; sem argumento: continua o programa depurado
G1:         MOV  RPCH,A1H           ; lembra o PC (para os comandos R e N)
            MOV  RPCL,A1L
            MOV  DPH,A1H
            MOV  DPL,A1L
            PUSH DPL                ; empilha o destino e "volta" para la
            PUSH DPH
            RET

; ---- W origem destino tamanho : copia da RAM para a EEPROM (verifica) ---------
;      Le blocos de ate 64 bytes da origem (RAM externa) e grava na EEPROM.
CMD_W:      MOV  A,NARG
            CJNE A,#3,H_ERRO
            MOV  A,A2H
            JNB  ACC.7,W_ERRO       ; destino precisa ser >= 8000h
W1:         MOV  A,A3H
            ORL  A,A3L
            JZ   W9
            MOV  R2,#64             ; bloco = 64 bytes, ou menos no final
            MOV  A,A3H
            JNZ  W2
            MOV  A,A3L
            CLR  C
            SUBB A,#64
            JNC  W2
            MOV  R2,A3L
W2:         MOV  A,R2
            MOV  R3,A
            MOV  R0,#XBUF
            MOV  DPH,A1H
            MOV  DPL,A1L
W3:         MOVX A,@DPTR
            MOV  @R0,A
            INC  R0
            INC  DPTR
            DJNZ R3,W3
            MOV  A1H,DPH
            MOV  A1L,DPL
            MOV  DPH,A2H
            MOV  DPL,A2L
            MOV  R0,#XBUF
            MOV  A,R2
            MOV  R7,A
            CALL  EEPROG
            JC   W_ERR2
            MOV  A2H,DPH
            MOV  A2L,DPL
            MOV  A,A3L              ; tamanho -= R2
            CLR  C
            SUBB A,R2
            MOV  A3L,A
            MOV  A,A3H
            SUBB A,#0
            MOV  A3H,A
            SJMP W1
W9:         MOV  DPTR,#MSG_OK
            JMP  PRS
W_ERRO:     JMP  CMD_ERRO
W_ERR2:     LJMP F_ERR2

; ---- L [addr] : recebe um arquivo por XMODEM-CRC e grava em addr ---------------
;      addr < 8000h -> RAM;  addr >= 8000h -> EEPROM (gravada e verificada).
;      No terminal (Tera Term, minicom...) escolha: Arquivo > Transferir >
;      XMODEM > Enviar, opcao CRC (nao 1K).
CMD_L:      MOV  A,NARG
            JZ   W_ERRO
            MOV  DPTR,#MSG_XMODEM
            CALL  PRS
            MOV  BLK,#1
            MOV  NBLK,#0
            MOV  ERRC,#60           ; ~60 s para o usuario iniciar o envio
XR_HS:      MOV  A,#'C'             ; 'C' = "aceito CRC, pode mandar"
            CALL  PUTC
            CALL  GETCT
            JNC  XR_GOT
            DJNZ ERRC,XR_HS
            SJMP XR_TMO
XR_GOT:     MOV  ERRC,#10
XR_CMD:     CJNE A,#SOH,XR_C1
            SJMP XR_BLOCO
XR_C1:      CJNE A,#EOT,XR_C2
            MOV  A,#ACK
            CALL  PUTC
            MOV  DPTR,#MSG_RECEB
            CALL  PRS
            MOV  A,NBLK
            CALL  PHEX
            MOV  DPTR,#MSG_BLOCOS
            JMP  PRS
XR_C2:      CJNE A,#CAN,XR_C3
            SJMP XR_CANCEL
XR_C3:      CALL  GETCT             ; lixo: tenta de novo
            JNC  XR_CMD
XR_TMO:     MOV  DPTR,#MSG_TMO
            JMP  PRS
XR_CANCEL:  MOV  DPTR,#MSG_CANC
            JMP  PRS
            ; ---- recebe um bloco: numero, complemento, 128 dados, CRC (2 bytes)
XR_BLOCO:   CALL  GETCT
            JC   XR_RUIM
            MOV  T0,A               ; numero do bloco
            CALL  GETCT
            JC   XR_RUIM
            MOV  T1,A               ; complemento
            MOV  CRCH,#0
            MOV  CRCL,#0
            MOV  R0,#XBUF
            MOV  R4,#128
XR_D:       CALL  GETCT
            JC   XR_RUIM
            CALL  CRCUPD
            MOV  @R0,A
            INC  R0
            DJNZ R4,XR_D
            CALL  GETCT             ; CRC alto
            JC   XR_RUIM
            CALL  CRCUPD
            CALL  GETCT             ; CRC baixo
            JC   XR_RUIM
            CALL  CRCUPD
            MOV  A,CRCH             ; CRC dos dados + CRC recebido deve dar 0
            ORL  A,CRCL
            JNZ  XR_RUIM
            MOV  A,T0               ; bloco + ~bloco = FFh ?
            ADD  A,T1
            INC  A
            JNZ  XR_RUIM
            MOV  A,T0
            CJNE A,BLK,XR_OUT
            ; ---- bloco esperado: grava no destino
            MOV  DPH,A1H
            MOV  DPL,A1L
            MOV  R0,#XBUF
            MOV  A,DPH
            JB   ACC.7,XR_EE
            MOV  R4,#128            ; RAM: copia direto
XR_R:       MOV  A,@R0
            MOVX @DPTR,A
            INC  R0
            INC  DPTR
            DJNZ R4,XR_R
            SJMP XR_OK
XR_EE:      MOV  R7,#128            ; EEPROM: paginas de 64 + verificacao
            CALL  EEPROG
            JC   XR_ERRGRV
XR_OK:      MOV  A1H,DPH
            MOV  A1L,DPL
            INC  BLK
            INC  NBLK
            MOV  ERRC,#10
            MOV  A,#ACK
            CALL  PUTC
            CALL  GETCT
            JNC  XR_CMDL
            SJMP XR_TMOL
XR_OUT:     INC  A                  ; duplicado (bloco anterior)?  ACK e ignora
            CJNE A,BLK,XR_CANCEL2
            MOV  A,#ACK
            CALL  PUTC
            CALL  GETCT
            JNC  XR_CMDL
            SJMP XR_TMOL
XR_RUIM:    CALL  GETCT             ; descarta o que ainda estiver chegando
            JNC  XR_RUIM
            DJNZ ERRC,XR_NAK
            SJMP XR_CANCEL2
XR_NAK:     MOV  A,#NAK
            CALL  PUTC
            CALL  GETCT
            JNC  XR_CMDL
            SJMP XR_TMOL
XR_ERRGRV:  MOV  A,#CAN
            CALL  PUTC
            MOV  A,#CAN
            CALL  PUTC
            MOV  DPTR,#MSG_ERRGRV
            JMP  PRS
XR_CANCEL2: MOV  A,#CAN
            CALL  PUTC
            MOV  A,#CAN
            CALL  PUTC
            SJMP XR_CANL
XR_CMDL:    LJMP XR_CMD
XR_TMOL:    LJMP XR_TMO
XR_CANL:    LJMP XR_CANCEL

; CRCUPD: atualiza o CRC-16 (polinomio 1021h, valor inicial 0) com o byte A.
;         A e preservado.
CRCUPD:     PUSH ACC
            XRL  A,CRCH
            MOV  CRCH,A
            MOV  R3,#8
CU1:        MOV  A,CRCL
            CLR  C
            RLC  A
            MOV  CRCL,A
            MOV  A,CRCH
            RLC  A
            MOV  CRCH,A
            JNC  CU2
            XRL  CRCH,#10h
            XRL  CRCL,#21h
CU2:        DJNZ R3,CU1
            POP  ACC
            RET

; ---- V [n [addr]] : mostra/altera os vetores de interrupcao -------------------
;      n = 0 INT0, 1 TIMER0, 2 INT1, 3 TIMER1, 4 SERIAL, 5 TIMER2
CMD_V:      MOV  A,NARG
            JZ   V_LISTA
            CJNE A,#2,V_ERRO
            MOV  A,A1L
            CLR  C
            SUBB A,#6
            JNC  V_ERRO             ; n deve ser 0..5
            MOV  A,A1L              ; endereco = FFC0h + 8n
            RL   A
            RL   A
            RL   A
            ADD  A,#0C0h
            MOV  DPL,A
            MOV  DPH,#0FFh
            MOV  R0,#XBUF
            MOV  @R0,#02h           ; LJMP addr
            INC  R0
            MOV  A,A2H
            MOV  @R0,A
            INC  R0
            MOV  A,A2L
            MOV  @R0,A
            MOV  R0,#XBUF
            MOV  R7,#3
            CALL  EEPROGI
            JC   V_ERR2
V_LISTA:    MOV  R2,#0
V_L1:       CALL  CRLF
            MOV  A,R2
            ADD  A,#'0'
            CALL  PUTC
            MOV  A,#'='
            CALL  PUTC
            MOV  A,R2
            RL   A
            RL   A
            RL   A
            ADD  A,#0C0h
            MOV  DPL,A
            MOV  DPH,#0FFh
            MOVX A,@DPTR
            CALL  PHEX              ; opcode (02 = LJMP)
            CALL  PSPC
            INC  DPTR
            MOVX A,@DPTR
            CALL  PHEX
            INC  DPTR
            MOVX A,@DPTR
            CALL  PHEX
            INC  R2
            CJNE R2,#6,V_L1
            RET
V_ERRO:     JMP  CMD_ERRO
V_ERR2:     LJMP F_ERR2

; ---- B [end] : executa o programa que comeca em end (padrao C000) --------------
;      O monitor NAO conhece o BASIC nem nenhuma outra linguagem: qualquer
;      programa carregado por XMODEM pode ser iniciado aqui.
CMD_B:      MOV  A,NARG
            JNZ  CB1
            LJMP BOOT
CB1:        MOV  DPH,A1H
            MOV  DPL,A1L
            LJMP BOOT1

; ---- T : tabela dos 4 "compartimentos" de 8 KB da EEPROM ----------------------
CMD_T:      MOV  R2,#4
            MOV  DPTR,#8000h
            MOV  A1H,#80h
T1L:        CALL  CRLF
            MOV  DPH,A1H
            MOV  DPL,#0
            CALL  PHEXW
            CALL  PSPC
            MOV  R3,#4
T2L:        MOVX A,@DPTR            ; primeiros 4 bytes do compartimento
            CALL  PHEX
            CALL  PSPC
            INC  DPTR
            DJNZ R3,T2L
            MOV  DPH,A1H
            MOV  DPL,#0
            MOVX A,@DPTR
            CPL  A
            JNZ  T3
            MOV  DPTR,#MSG_VAZIO
            SJMP T4
T3:         MOV  DPTR,#MSG_USADO
T4:         CALL  PRS
            MOV  A,A1H
            ADD  A,#20h
            MOV  A1H,A
            DJNZ R2,T1L
            RET

;==============================================================================
;  TEXTOS  (ficam no flash; terminam com 0)
;==============================================================================
MSG_BANNER: DB CR,LF,'Mutirao 8031/S52 - Monitor v1.04',CR,LF,0
MSG_BOOT:   DB CR,LF,'Iniciando programa...',CR,LF,0
MSG_SEMPRG: DB CR,LF,'Nenhum programa neste slot.',CR,LF,0
MSG_MON:    DB CR,LF,'Monitor. ? = ajuda',0
MSG_APAGA:  DB BS,' ',BS,0
MSG_ESPACO: DB CR,LF,'espaco ',0
MSG_ERRGRV: DB CR,LF,'ERRO de gravacao',0
MSG_IGUAIS: DB CR,LF,'iguais',0
MSG_OK:     DB CR,LF,'OK',0
MSG_XMODEM: DB CR,LF,'Envie por XMODEM-CRC...',0
MSG_RECEB:  DB CR,LF,'Recebidos ',0
MSG_BLOCOS: DB 'h blocos de 128 bytes',0
MSG_TMO:    DB CR,LF,'Tempo esgotado',0
MSG_CANC:   DB CR,LF,'Cancelado',0
MSG_VTERR:  DB CR,LF,'EEPROM nao grava!',0
MSG_VAZIO:  DB 'vazio',0
MSG_USADO:  DB 'ocupado',0
MSG_AJUDA:  DB CR,LF
            DB 'Memoria: D dump  E edita  F preenche  M copia  K compara  H busca',CR,LF
            DB 'Espaco: S X|C|I   Programas: G exec  B boot  U desmonta  A monta',CR,LF
            DB 'Arquivos: L XMODEM  I HEX  X envia  C CRC  W RAM->EEPROM',CR,LF
            DB 'Depurar: R regs  N passo  O parada   Slots: T J P V',CR,LF
            DB 'Sistema: Q RAM  Z teste  Y baud  @ relogio',CR,LF
            DB '? letra = ajuda do comando',0
MSG_SEMAJ:  DB CR,LF,'sem ajuda (carregue AJUDA: L B800)',0

            ;==============================================================================
;  EXTENSOES DO MONITOR v1.02
;  P protecao de slots | C CRC | I carga Intel HEX | X envia por XMODEM
;  Q teste de RAM | Z autoteste da placa | R registradores | N passo a passo
;  O ponto de parada (breakpoint) | G sem argumento = continua
;==============================================================================
;  Variaveis novas na RAM interna 08h-1Fh (bancos 1-3, que ninguem usa):
RPCH        DATA 09h        ; PC salvo do programa depurado (alto)
RPCL        DATA 0Ah
RA          DATA 0Bh        ; acumulador salvo
RB          DATA 0Ch        ; registrador B salvo
RPSW        DATA 0Dh        ; PSW salvo
RSP         DATA 0Eh        ; SP salvo (pilha do programa depurado)
RDPH        DATA 0Fh
RDPL        DATA 10h
RR0         DATA 11h        ; R0..R7 salvos: 11h..18h
RR1         DATA 12h
RR2         DATA 13h
RR3         DATA 14h
RR4         DATA 15h
RR5         DATA 16h
RR6         DATA 17h
RR7         DATA 18h
BPH         DATA 19h        ; endereco do breakpoint armado (0 = nenhum)
BPL         DATA 1Ah
BPO         DATA 1Bh        ; 3 bytes originais substituidos pelo LCALL (1Bh..1Dh)
STEPN       DATA 1Eh        ; passos que faltam
SFLAG       DATA 1Fh        ; 0 normal | 1 iniciando passo | 2 usuario executando 1 instrucao

PROT        EQU  0FFF0h     ; 4 bytes na EEPROM: protecao dos slots 8000,A000,C000,E000
                            ;   00h = protegido, qualquer outro valor (FFh) = livre

; PRI: imprime a string que vem LOGO APOS o CALL (terminada em 0) e continua depois dela.
;      Truque: o endereco de retorno na pilha aponta para o texto.
PRI:        POP  DPH
            POP  DPL
            CALL PRS
            INC  DPTR               ; pula o zero final
            PUSH DPL
            PUSH DPH
            RET

; PHEXB: imprime A em hexa seguido de um espaco
PHEXB:      CALL PHEX
            JMP  PSPC

;==============================================================================
;  P  -  PROTECAO DOS SLOTS DA EEPROM
;==============================================================================
;  P            lista o estado dos 4 slots
;  P end        protege o slot que contem end        (ex.: P C000)
;  P end 0      libera o slot que contem end
;  P FF80 0     libera as gravacoes em FF80-FFFF (catalogo, vetores, protecoes)
;  P FF80       protege essa area de novo
;  Gravacoes (E, F, M, W, L, I) num slot protegido sao recusadas.  A area
;  FF80-FFFF e reservada ao monitor: so grava ali quem liberar com P FF80 0 (ate o reset).
CMD_P:      MOV  A,NARG
            JZ   P_LISTA
            MOV  A,A1H
            CJNE A,#0FFh,P_SLOT
            MOV  A,A1L
            CLR  C
            SUBB A,#80h
            JC   P_SLOT
            SETB CATFREE            ; P FF80 0 libera ; P FF80 protege de novo
            MOV  A,NARG
            CJNE A,#2,P_CAT1
            MOV  A,A2L
            JZ   P_CAT2
P_CAT1:     CLR  CATFREE
P_CAT2:     RET
P_SLOT:     MOV  A,A1H
            RL   A
            RL   A
            RL   A
            ANL  A,#3               ; numero do slot (0..3)
            ADD  A,#LOW PROT
            MOV  DPL,A
            MOV  DPH,#HIGH PROT
            MOV  R1,#XBUF
            MOV  @R1,#0             ; 00h = protegido
            MOV  A,NARG
            CJNE A,#2,P_GRAVA
            MOV  A,A2L
            JNZ  P_GRAVA
            MOV  @R1,#0FFh          ; "P end 0" libera
P_GRAVA:    MOV  R0,#XBUF
            MOV  R7,#1
            CALL EEPROGI
            JC   P_ERRO
            RET
P_ERRO:     JMP  F_ERR2
P_LISTA:    MOV  R2,#4
            MOV  A1H,#80h
P1:         CALL CRLF
            MOV  DPH,A1H
            MOV  DPL,#0
            CALL PHEXW
            CALL PSPC
            MOV  A,A1H
            RL   A
            RL   A
            RL   A
            ANL  A,#3
            ADD  A,#LOW PROT
            MOV  DPL,A
            MOV  DPH,#HIGH PROT
            MOVX A,@DPTR
            JZ   P2
            CALL PRI
            DB   'livre',0
            SJMP P3
P2:         CALL PRI
            DB   'PROTEGIDO',0
P3:         MOV  A,A1H
            ADD  A,#20h
            MOV  A1H,A
            DJNZ R2,P1
            CALL CRLF
            CALL PRI
            DB   'FF80 ',0
            JB   CATFREE,P4
            CALL PRI
            DB   'reservado ao monitor',0
            RET
P4:         CALL PRI
            DB   'LIBERADO ate o reset',0
            RET

; EEPROGI: gravacao INTERNA do monitor (catalogo, vetores, protecoes): ignora a
;          guarda de FF80-FFFF.  Os comandos do usuario chamam EEPROG direto.
EEPROGI:    SETB CATOK
            CALL EEPROG
            CLR  CATOK              ; CLR de bit nao altera o carry (C=1 se deu erro)
            RET

; PCHECK: chamada no inicio de EEPROG.  C=1 se o destino (DPTR) esta protegido.
;   * FF80-FFFF (catalogo de slots, vetores, protecoes) e RESERVADO ao monitor:
;     as gravacoes dos comandos E, F, M, W, L, I ali sao recusadas, a menos que o
;     usuario libere com "P FF80 0" (vale ate o reset; "P FF80" protege de novo).
;   * Fora dessa area vale a protecao por slot do comando P.
PCHECK:     JB   CATOK,PC_LIVRE     ; gravacao interna do monitor
            MOV  A,DPH
            CPL  A
            JNZ  PC1
            MOV  A,DPL
            CLR  C
            SUBB A,#80h
            JC   PC1                ; abaixo de FF80: segue a regra por slot
            JB   CATFREE,PC1        ; liberado pelo usuario: ainda vale a protecao do slot E000
            CALL PRI
            DB   CR,LF,'FF80-FFFF reservado ao monitor (P FF80 0 libera)',0
            SETB C
            RET
PC1:        MOV  A,DPH
            RL   A
            RL   A
            RL   A
            ANL  A,#3
            ADD  A,#LOW PROT
            PUSH DPH
            PUSH DPL
            MOV  DPL,A
            MOV  DPH,#HIGH PROT
            MOVX A,@DPTR
            POP  DPL
            POP  DPH
            JNZ  PC_LIVRE
            CALL PRI
            DB   CR,LF,'slot PROTEGIDO',0
            SETB C
            RET
PC_LIVRE:   CLR  C
            RET

;==============================================================================
;  C ini fim  -  CRC-16 (o mesmo do XMODEM) de uma faixa de memoria
;==============================================================================
CMD_C:      MOV  A,NARG
            CJNE A,#2,C_ERRO
            MOV  CRCH,#0
            MOV  CRCL,#0
C1:         MOV  DPH,A1H
            MOV  DPL,A1L
            CALL RDB
            CALL CRCUPD
            MOV  A,A1L
            XRL  A,A2L
            JNZ  C2
            MOV  A,A1H
            XRL  A,A2H
            JZ   C9
C2:         INC  A1L
            MOV  A,A1L
            JNZ  C1
            INC  A1H
            SJMP C1
C9:         CALL CRLF
            MOV  A,CRCH
            CALL PHEX
            MOV  A,CRCL
            JMP  PHEX
C_ERRO:     JMP  CMD_ERRO

;==============================================================================
;  I  -  recebe um arquivo Intel HEX (texto) colado/enviado pela serial
;==============================================================================
;  Cada linha:  :LLAAAATT dd dd ... CC   (LL bytes, endereco AAAA, tipo TT,
;  CC = complemento da soma).  Tipo 00 = dados, 01 = fim.  Enderecos < 8000
;  vao para a RAM, >= 8000 para a EEPROM.  Um '.' por linha boa, '!' por ruim.
;  Dica: no terminal, configure um atraso de ~15 ms por linha (a EEPROM
;  demora ~10 ms para gravar cada linha).  ESC cancela.
CMD_I:      CALL PRI
            DB   CR,LF,'Envie o arquivo .hex (ESC cancela)...',0
            MOV  NBLK,#0
            MOV  ERRC,#0
HX_NEXT:    CALL GETC
            CJNE A,#ESC_,HX_N1
            SJMP HX_FIM
HX_N1:      CJNE A,#':',HX_NEXT
            MOV  T0,#0              ; soma de verificacao
            CALL HXBYTE
            JC   HX_BAD
            MOV  R4,A               ; comprimento
            CALL HXBYTE
            JC   HX_BAD
            MOV  A2H,A
            CALL HXBYTE
            JC   HX_BAD
            MOV  A2L,A
            CALL HXBYTE
            JC   HX_BAD
            MOV  R5,A               ; tipo
            MOV  A,R4
            JZ   HX_CK
            CLR  C
            SUBB A,#129             ; mais de 128 bytes: recusa
            JNC  HX_BAD
            MOV  A,R4
            MOV  R3,A
            MOV  R0,#XBUF
HX_D:       CALL HXBYTE
            JC   HX_BAD
            MOV  @R0,A
            INC  R0
            DJNZ R3,HX_D
HX_CK:      CALL HXBYTE
            JC   HX_BAD
            MOV  A,T0
            JNZ  HX_BAD             ; a soma de todos os bytes deve dar 00h
            MOV  A,R5
            JZ   HX_DATA
            CJNE A,#1,HX_OKR        ; tipos 02..05 sao ignorados
            SJMP HX_FIM
HX_DATA:    MOV  DPH,A2H
            MOV  DPL,A2L
            MOV  R0,#XBUF
            MOV  A,R4
            JZ   HX_OKR
            MOV  R7,A
            MOV  A,DPH
            JB   ACC.7,HX_EE
HX_RAM:     MOV  A,@R0
            MOVX @DPTR,A
            INC  R0
            INC  DPTR
            DJNZ R7,HX_RAM
            SJMP HX_OKR
HX_EE:      CALL EEPROG
            JC   HX_BAD
HX_OKR:     INC  NBLK
            MOV  A,#'.'
            CALL PUTC
            SJMP HX_NEXT
HX_BAD:     INC  ERRC
            MOV  A,#'!'
            CALL PUTC
            SJMP HX_NEXT
HX_FIM:     CALL PRI
            DB   CR,LF,'linhas ok: ',0
            MOV  A,NBLK
            CALL PHEX
            CALL PRI
            DB   '  com erro: ',0
            MOV  A,ERRC
            JMP  PHEX

; HXBYTE: le 2 caracteres hexa da serial -> A.  Soma em T0.  C=1 se invalido.
HXBYTE:     CALL HXNIB
            JC   HXB9
            SWAP A
            MOV  T1,A
            CALL HXNIB
            JC   HXB9
            ORL  A,T1
            MOV  T1,A
            ADD  A,T0
            MOV  T0,A
            MOV  A,T1
            CLR  C
HXB9:       RET
HXNIB:      CALL GETC
            CLR  C
            SUBB A,#'a'             ; minuscula -> maiuscula
            JC   HXN1
            ADD  A,#'A'
            SJMP HXN2
HXN1:       ADD  A,#'a'
HXN2:       JMP  HEXVAL

;==============================================================================
;  X ini fim  -  ENVIA uma faixa de memoria ao PC por XMODEM-CRC (backup)
;==============================================================================
;  Inicie o recebimento no terminal (XMODEM, CRC).  O ultimo bloco e
;  completado com 1Ah.
CMD_X:      MOV  A,NARG
            CJNE A,#2,X_ERRO
            SJMP X_GO
X_ERRO:     JMP  CMD_ERRO
X_GO:
            CALL PRI
            DB   CR,LF,'Inicie o recebimento XMODEM-CRC no terminal...',0
            MOV  BLK,#1
            MOV  ERRC,#60
XS_ESP:     CALL GETCT
            JC   XS_E1
            CJNE A,#'C',XS_E2
            SJMP XS_BLK0
XS_E2:      CJNE A,#CAN,XS_E1
            SJMP XS_CANC
XS_E1:      DJNZ ERRC,XS_ESP
XS_CANC:    JMP  XR_CANCEL
XS_BLK0:    MOV  R2,#0              ; 1 = ja enviou o ultimo byte
XS_BLK:     MOV  A3H,A1H            ; guarda o inicio do bloco (para reenviar)
            MOV  A3L,A1L
            MOV  NBLK,R2
            MOV  ERRC,#10
XS_TX:      MOV  A,#SOH
            CALL PUTC
            MOV  A,BLK
            CALL PUTC
            MOV  A,BLK
            CPL  A
            CALL PUTC
            MOV  CRCH,#0
            MOV  CRCL,#0
            MOV  R4,#128
XS_BYTE:    MOV  A,R2
            JNZ  XS_PAD
            MOV  DPH,A1H
            MOV  DPL,A1L
            CALL RDB
            MOV  B,A
            MOV  A,A1L
            XRL  A,A2L
            JNZ  XS_ADV
            MOV  A,A1H
            XRL  A,A2H
            JNZ  XS_ADV
            MOV  R2,#1              ; era o ultimo byte
            SJMP XS_OUT
XS_ADV:     INC  A1L
            MOV  A,A1L
            JNZ  XS_OUT
            INC  A1H
            SJMP XS_OUT
XS_PAD:     MOV  B,#1Ah
XS_OUT:     MOV  A,B
            CALL CRCUPD
            CALL PUTC
            DJNZ R4,XS_BYTE
            MOV  A,CRCH
            CALL PUTC
            MOV  A,CRCL
            CALL PUTC
            CALL GETCT
            JC   XS_RETRY
            CJNE A,#ACK,XS_N1
            MOV  A,R2
            JNZ  XS_EOT
            INC  BLK
            SJMP XS_BLK
XS_N1:      CJNE A,#CAN,XS_RETRY
            JMP  XS_CANC
XS_RETRY:   MOV  A1H,A3H            ; reenvia o mesmo bloco
            MOV  A1L,A3L
            MOV  R2,NBLK
            DJNZ ERRC,XS_TXL
            JMP  XS_CANC
XS_TXL:     JMP  XS_TX
XS_EOT:     MOV  A,#EOT
            CALL PUTC
            CALL GETCT
            JC   XS_EOT
            CJNE A,#ACK,XS_EOT
            JMP  P_OKMSG
P_OKMSG:    MOV  DPTR,#MSG_OK
            JMP  PRS

;==============================================================================
;  Q  -  teste completo da RAM 0000-7FFF  (APAGA a RAM!)
;==============================================================================
;  Tres passagens: 55h, AAh e um padrao que depende do endereco (acusa linhas
;  de endereco em curto ou soltas).  Para no primeiro erro.
QPAT:       MOV  A,R2
            JNZ  QP1
            MOV  A,#55h
            RET
QP1:        DEC  A
            JNZ  QP2
            MOV  A,#0AAh
            RET
QP2:        MOV  A,DPL
            XRL  A,DPH
            XRL  A,#0A5h
            RET
CMD_Q:      CALL PRI
            DB   CR,LF,'Testando RAM 0000-7FFF (apaga tudo)',0
            MOV  R2,#0
Q_PASS:     MOV  DPTR,#0
Q_W:        CALL QPAT
            MOVX @DPTR,A
            INC  DPTR
            MOV  A,DPH
            JNB  ACC.7,Q_W
            MOV  DPTR,#0
Q_R:        CALL QPAT
            MOV  B,A
            MOVX A,@DPTR
            CJNE A,B,Q_ERR
            INC  DPTR
            MOV  A,DPH
            JNB  ACC.7,Q_R
            MOV  A,#'.'
            CALL PUTC
            INC  R2
            CJNE R2,#3,Q_PASS
            MOV  DPTR,#MSG_OK
            JMP  PRS
Q_ERR:      MOV  R3,A
            CALL PRI
            DB   CR,LF,'ERRO em ',0
            CALL PHEXW
            CALL PRI
            DB   ' esperado ',0
            MOV  A,B
            CALL PHEX
            CALL PRI
            DB   ' lido ',0
            MOV  A,R3
            JMP  PHEX

;==============================================================================
;  Z  -  autoteste rapido da placa modificada
;==============================================================================
;  1) cada linha de endereco da RAM (A0..A14); 2) executar codigo na RAM;
;  3) EEPROM vista como dados e como codigo; 4) gravar na EEPROM.
CMD_Z:      CALL PRI
            DB   CR,LF,'RAM linhas de endereco: ',0
            MOV  DPTR,#0
            MOV  A,#55h
            MOVX @DPTR,A
            MOV  R2,#0              ; numero da linha (A0..A14)
            MOV  DPTR,#1
Z1:         MOV  A,#0AAh
            MOVX @DPTR,A
            MOV  R3,DPH
            MOV  R4,DPL
            MOV  DPTR,#0
            MOVX A,@DPTR
            CJNE A,#55h,Z_FALHA1
            MOV  DPH,R3
            MOV  DPL,R4
            MOV  A,DPL              ; DPTR = DPTR * 2
            ADD  A,DPL
            MOV  DPL,A
            MOV  A,DPH
            RLC  A
            MOV  DPH,A
            INC  R2
            JNB  ACC.7,Z1           ; vai ate passar de 7FFF
            CALL PRI
            DB   'ok',0
            SJMP Z2
Z_FALHA1:   CALL PRI
            DB   'FALHA perto de A',0
            MOV  A,R2
            CALL PNIB
Z2:         CALL PRI
            DB   CR,LF,'RAM executa codigo (/PSEN): ',0
            MOV  DPTR,#2000h
            MOV  A,#74h             ; MOV A,#55h
            MOVX @DPTR,A
            INC  DPTR
            MOV  A,#55h
            MOVX @DPTR,A
            INC  DPTR
            MOV  A,#22h             ; RET
            MOVX @DPTR,A
            CLR  A
            CALL 2000h
            CJNE A,#55h,Z_F2
            CALL PRI
            DB   'ok',0
            SJMP Z3
Z_F2:       CALL PRI
            DB   'FALHA',0
Z3:         CALL PRI
            DB   CR,LF,'EEPROM dados = codigo: ',0
            MOV  DPTR,#8000h
            MOV  R3,#16
Z3L:        MOVX A,@DPTR
            MOV  B,A
            CLR  A
            MOVC A,@A+DPTR
            CJNE A,B,Z_F3
            INC  DPTR
            DJNZ R3,Z3L
            CALL PRI
            DB   'ok',0
            SJMP Z4
Z_F3:       CALL PRI
            DB   'FALHA',0
Z4:         CALL PRI
            DB   CR,LF,'EEPROM grava: ',0
            MOV  DPTR,#0FFFEh       ; byte reservado (pagina de vetores)
            MOVX A,@DPTR
            MOV  R2,A               ; original
            CPL  A
            MOV  R1,#XBUF
            MOV  @R1,A
            MOV  R0,#XBUF
            MOV  R7,#1
            CALL EEPROGI
            JC   Z_F4
            MOV  DPTR,#0FFFEh
            MOV  A,R2
            MOV  R1,#XBUF
            MOV  @R1,A
            MOV  R0,#XBUF
            MOV  R7,#1
            CALL EEPROGI
            JC   Z_F4
            CALL PRI
            DB   'ok',0
            RET
Z_F4:       CALL PRI
            DB   'FALHA (fios F4-F8?)',0
            RET

;==============================================================================
;  DEPURADOR:  R (registradores), N (passo a passo), O (ponto de parada),
;              G sem argumento (continua).
;==============================================================================
;  COMO FUNCIONA O PASSO A PASSO (a parte mais esperta):
;  O 8051 tem uma regra: depois de um RETI, executa PELO MENOS UMA instrucao
;  antes de aceitar outra interrupcao.  Entao:
;     1. dentro da rotina de INT0 (INT0_STUB/STEP_ISR) pedimos uma nova INT0
;        por software (SETB IE0) - ela fica pendente, pois ja estamos "dentro";
;     2. restauramos os registradores do programa e damos RETI para o PC dele;
;     3. o programa executa UMA instrucao e a INT0 pendente e atendida,
;        devolvendo o controle a nos, que mostramos o estado e repetimos.
;  Limitacoes: INT0 fica reservada durante o passo; as demais interrupcoes
;  ficam desligadas.
;
; INT0_STUB: o vetor 0003h salta para ca; se nao estamos depurando, repassa a
;            interrupcao ao programa do usuario (tabela de vetores).
INT0_STUB:  PUSH ACC
            MOV  A,SFLAG
            JZ   IS_NORM
            JMP  STEP_ISR
IS_NORM:    POP  ACC
            LJMP VTAB+0*8

; REGS: mostra o estado salvo e a proxima instrucao
REGS:       CALL PRI
            DB   CR,LF,'PC=',0
            MOV  DPH,RPCH
            MOV  DPL,RPCL
            CALL PHEXW
            CALL PRI
            DB   ' A=',0
            MOV  A,RA
            CALL PHEXB
            CALL PRI
            DB   'B=',0
            MOV  A,RB
            CALL PHEXB
            CALL PRI
            DB   'PSW=',0
            MOV  A,RPSW
            CALL PHEXB
            CALL PRI
            DB   'SP=',0
            MOV  A,RSP
            CALL PHEXB
            CALL PRI
            DB   'DPTR=',0
            MOV  DPH,RDPH
            MOV  DPL,RDPL
            CALL PHEXW
            CALL PRI
            DB   CR,LF,'R0-R7=',0
            MOV  R0,#RR0
            MOV  R3,#8
RG1:        MOV  A,@R0
            CALL PHEXB
            INC  R0
            DJNZ R3,RG1
            MOV  A1H,RPCH
            MOV  A1L,RPCL
            JMP  DIS1               ; mostra a proxima instrucao

CMD_R:      MOV  A,NARG
            JZ   RG0
            MOV  RPCH,A1H
            MOV  RPCL,A1L
RG0:        JMP  REGS

; BP_RESTAURA: devolve ao programa os 3 bytes que o breakpoint tinha trocado
BP_REST:    MOV  A,BPH
            JZ   BPR9
            MOV  DPH,BPH
            MOV  DPL,BPL
            MOV  A,BPO
            MOVX @DPTR,A
            INC  DPTR
            MOV  A,BPO+1
            MOVX @DPTR,A
            INC  DPTR
            MOV  A,BPO+2
            MOVX @DPTR,A
            MOV  BPH,#0
BPR9:       RET

; O [end]  arma um breakpoint (so na RAM executavel 2000-7FFF); sem argumento
;          desarma.  Troca 3 bytes por LCALL BRK_ENTRY; o breakpoint e de
;          uso unico (ao parar, o programa original e restaurado).
CMD_O:      CALL BP_REST
            MOV  A,NARG
            JZ   O9
            MOV  A,A1H
            CLR  C
            SUBB A,#20h
            JC   O_ERRO
            MOV  A,A1H
            JB   ACC.7,O_ERRO
            MOV  DPH,A1H
            MOV  DPL,A1L
            MOVX A,@DPTR
            MOV  BPO,A
            INC  DPTR
            MOVX A,@DPTR
            MOV  BPO+1,A
            INC  DPTR
            MOVX A,@DPTR
            MOV  BPO+2,A
            MOV  DPH,A1H
            MOV  DPL,A1L
            MOV  A,#12h             ; LCALL
            MOVX @DPTR,A
            INC  DPTR
            MOV  A,#HIGH BRK_ENTRY
            MOVX @DPTR,A
            INC  DPTR
            MOV  A,#LOW BRK_ENTRY
            MOVX @DPTR,A
            MOV  BPH,A1H
            MOV  BPL,A1L
O9:         RET
O_ERRO:     JMP  CMD_ERRO

; BRK_ENTRY: o programa chegou ao breakpoint (executou o LCALL que plantamos)
BRK_ENTRY:  MOV  RA,A
            MOV  RB,B
            MOV  RPSW,PSW
            MOV  RDPH,DPH
            MOV  RDPL,DPL
            MOV  RR0,R0
            MOV  RR1,R1
            MOV  RR2,R2
            MOV  RR3,R3
            MOV  RR4,R4
            MOV  RR5,R5
            MOV  RR6,R6
            MOV  RR7,R7
            POP  RPCH               ; o LCALL empilhou o endereco seguinte (bp+3)
            POP  RPCL
            MOV  RSP,SP
            CLR  C
            MOV  A,RPCL
            SUBB A,#3
            MOV  RPCL,A
            MOV  A,RPCH
            SUBB A,#0
            MOV  RPCH,A
            CALL BP_REST
            CALL PRI
            DB   CR,LF,'*** parada em breakpoint ***',0
            CALL REGS
            JMP  MON1

; CONTINUA: G sem argumento - restaura todo o contexto salvo e segue no PC
CONTINUA:   MOV  SP,RSP
            PUSH RPCL
            PUSH RPCH
            MOV  PSW,RPSW
            MOV  R0,RR0
            MOV  R1,RR1
            MOV  R2,RR2
            MOV  R3,RR3
            MOV  R4,RR4
            MOV  R5,RR5
            MOV  R6,RR6
            MOV  R7,RR7
            MOV  DPH,RDPH
            MOV  DPL,RDPL
            MOV  B,RB
            MOV  A,RA
            RET

; N [n]  executa n instrucoes (padrao 1) a partir do PC salvo, mostrando o estado
CMD_N:      MOV  STEPN,#1
            MOV  A,NARG
            JZ   N1
            MOV  STEPN,A1L
N1:         MOV  SFLAG,#1
            MOV  TCON,#41h          ; timer 1 ligado (baud) + INT0 por borda
            MOV  IE,#81h            ; EA + EX0
            SETB IE0                ; dispara a INT0 (nunca volta para ca)
            SJMP $

STEP_ISR:   MOV  A,SFLAG
            CJNE A,#2,SI_PRIM
            POP  RA                 ; ACC empilhado pelo INT0_STUB
            POP  RPCH
            POP  RPCL
            MOV  A,RA               ; (recalcula o bit de paridade de PSW)
            MOV  RB,B
            MOV  RPSW,PSW
            MOV  RDPH,DPH
            MOV  RDPL,DPL
            MOV  RR0,R0
            MOV  RR1,R1
            MOV  RR2,R2
            MOV  RR3,R3
            MOV  RR4,R4
            MOV  RR5,R5
            MOV  RR6,R6
            MOV  RR7,R7
            MOV  RSP,SP             ; o monitor continua na pilha do usuario, acima do topo
            MOV  PSW,#0             ; o monitor trabalha no banco 0
            CALL REGS
            DJNZ STEPN,SI_RUN
            SJMP SI_SAI
SI_PRIM:    POP  ACC                ; descarta ACC e o retorno para CMD_N
            POP  ACC
            POP  ACC
SI_RUN:     MOV  SP,RSP
            PUSH RPCL
            PUSH RPCH
            MOV  PSW,RPSW
            MOV  R0,RR0
            MOV  R1,RR1
            MOV  R2,RR2
            MOV  R3,RR3
            MOV  R4,RR4
            MOV  R5,RR5
            MOV  R6,RR6
            MOV  R7,RR7
            MOV  DPH,RDPH
            MOV  DPL,RDPL
            MOV  B,RB
            MOV  SFLAG,#2
            MOV  A,RA
            SETB IE0                ; pendente: so e atendida depois do RETI + 1 instrucao
            RETI
SI_SAI:     MOV  SFLAG,#0
            MOV  IE,#0
            MOV  SP,#5Fh
            MOV  A,#LOW MON1
            PUSH ACC
            MOV  A,#HIGH MON1
            PUSH ACC
            RETI                    ; sai da "interrupcao" direto para o prompt

;==============================================================================
;  Y n  -  troca a velocidade da serial (so ate o proximo reset)
;==============================================================================
;  n: 1=1200 2=2400 3=4800 4=9600 5=19200 6=28800 7=57600 bps (cristal 11,0592 MHz).
;  O monitor avisa na velocidade antiga; depois mude o terminal para a nova.
;  baud = 11059200 / (384 * (256-TH1))   (x2 se SMOD=1, bit 7 de PCON)
CMD_Y:      MOV  A,NARG
            JZ   Y_ERRO
            MOV  A,A1L
            JZ   Y_ERRO
            CLR  C
            SUBB A,#8
            JNC  Y_ERRO
            MOV  A,A1L
            DEC  A
            MOV  R2,A
            MOV  DPTR,#YTAB
            MOVC A,@A+DPTR          ; valor de TH1
            MOV  R3,A
            MOV  A,R2
            ADD  A,#7
            MOVC A,@A+DPTR          ; 80h = SMOD ligado, 00h = desligado
            MOV  R4,A
            CALL PRI
            DB   CR,LF,'mude o terminal; Y 4 volta a 9600',0
Y1:         JNB  TI,Y1              ; espera acabar de transmitir
            MOV  A,R4
            MOV  PCON,A
            MOV  TH1,R3
            MOV  TL1,R3
            RET
Y_ERRO:     JMP  CMD_ERRO
YTAB:       DB 0E8h,0F4h,0FAh,0FDh,0FDh,0FFh,0FFh      ; TH1
            DB 00h,00h,00h,00h,80h,00h,80h             ; SMOD
;==============================================================================
;  OPCIONAIS (I2C) E MENU DE PARTIDA  -  monitor v1.02
;==============================================================================
;  Catalogo na EEPROM (pagina FF80-FFBF, sempre gravavel):
;     FF80      slot de partida padrao (0..3; outro valor = 2)
;     FF88...   4 nomes de 14 caracteres (FFh termina o nome)
CAT         EQU  0FF80h
CATNAME     EQU  0FF88h
SDA         BIT  90h               ; I2C: P1.0 = SDA, P1.1 = SCL (conector CN1)
SCL         BIT  91h

I2DLY:      NOP
            NOP
            RET
I2START:    SETB SDA
            SETB SCL
            CALL I2DLY
            CLR  SDA
            CALL I2DLY
            CLR  SCL
            RET
I2STOP:     CLR  SDA
            SETB SCL
            CALL I2DLY
            SETB SDA
            JMP  I2DLY
I2WR:       MOV  R6,#8              ; envia A; C=1 se ninguem respondeu (NAK)
I2W1:       RLC  A
            MOV  SDA,C
            SETB SCL
            CALL I2DLY
            CLR  SCL
            DJNZ R6,I2W1
            SETB SDA
            SETB SCL
            CALL I2DLY
            MOV  C,SDA
            CLR  SCL
            RET
; I2PROBE: A = endereco de 8 bits (escrita).  C=0 se existe um dispositivo la.
I2PROBE:    PUSH ACC
            CALL I2START
            POP  ACC
            CALL I2WR
            PUSH PSW
            CALL I2STOP
            POP  PSW
            RET

; OPCOES: procura RTC (68h) e backpack de LCD (27h ou 3Fh); so escreve se achar
OPCOES:     MOV  A,#0D0h
            CALL I2PROBE
            JC   OP1
            CALL PRI
            DB   CR,LF,'RTC detectado (I2C 68h)',0
OP1:        MOV  A,#4Eh
            CALL I2PROBE
            JC   OP2
            CALL PRI
            DB   CR,LF,'LCD detectado (I2C 27h)',0
OP2:        MOV  A,#7Eh
            CALL I2PROBE
            JC   OP3
            CALL PRI
            DB   CR,LF,'LCD detectado (I2C 3Fh)',0
OP3:        RET

; SLOTBASE: A = slot 0..3  ->  DPTR = 8000h + slot*2000h
SLOTBASE:   ANL  A,#3
            SWAP A
            RL   A
            ADD  A,#80h
            MOV  DPH,A
            MOV  DPL,#0
            RET

; DEFSLOT: A = slot de partida padrao
DEFSLOT:    MOV  DPTR,#CAT
            MOVX A,@DPTR
            MOV  B,A
            CLR  C
            SUBB A,#4
            MOV  A,B
            JC   DS1
            MOV  A,#2
DS1:        RET

; MENUL: lista os 4 slots
MENUL:      CALL CRLF
            MOV  R2,#0
MN1:        CALL CRLF
            MOV  A,R2
            ADD  A,#'0'
            CALL PUTC
            CALL PSPC
            CALL PSPC
            MOV  A,R2
            CALL SLOTBASE
            CALL PHEXW
            CALL PSPC
            CALL PSPC
            CLR  A
            MOVC A,@A+DPTR
            CPL  A
            JNZ  MN2
            CALL PRI
            DB   '(vazio)',0
            SJMP MN5
MN2:        MOV  A,R2
            MOV  B,#14
            MUL  AB
            ADD  A,#LOW CATNAME
            MOV  DPL,A
            MOV  DPH,#HIGH CATNAME
            MOVX A,@DPTR
            CPL  A
            JNZ  MN3
            CALL PRI
            DB   '(ocupado)',0
            SJMP MN5
MN3:        MOV  R3,#14
MN4:        MOVX A,@DPTR
            INC  DPTR
            CJNE A,#0FFh,MN4A
            SJMP MN5
MN4A:       JZ   MN5
            CALL PUTC
            DJNZ R3,MN4
MN5:        CALL DEFSLOT
            XRL  A,R2
            JNZ  MN6
            CALL PRI
            DB   '  [padrao]',0
MN6:        INC  R2
            CJNE R2,#4,MN1X
            RET
MN1X:       JMP  MN1

; MENU: lista, pergunta e espera ~4 s.  C=0: A = slot a iniciar; C=1: monitor
MENU:       CALL MENUL
            CALL PRI
            DB   CR,LF,'Tecle 0-3 = iniciar slot, outra tecla = monitor: ',0
            MOV  R2,#4
MN7:        CALL GETCT
            JNC  MN8
            DJNZ R2,MN7
            CALL DEFSLOT            ; ninguem teclou: slot padrao
            CLR  C
            RET
MN8:        CLR  C
            SUBB A,#'0'
            JC   MN9
            MOV  B,A
            CLR  C
            SUBB A,#4
            JNC  MN9
            MOV  A,B
            CLR  C
            RET
MN9:        SETB C
            RET

;==============================================================================
;  J  -  catalogo de slots
;==============================================================================
;  J            lista os slots        J n         slot n passa a ser o padrao
;  J n nome     da um nome (ate 14 letras) ao slot n   ex.: J 2 BASIC-52 V1.31
CMD_J:      MOV  A,NARG
            JNZ  J1
            JMP  MENUL
J1:         MOV  A,A1L
            CLR  C
            SUBB A,#4
            JNC  J_ERR
            MOV  R0,#LBUF
            CALL SKIPSP
            INC  R0                 ; passa a letra do comando
            CALL SKIPSP
J2:         MOV  A,@R0              ; pula o numero
            JZ   J_DEF
            CJNE A,#' ',J2A
            SJMP J3
J2A:        INC  R0
            SJMP J2
J3:         CALL SKIPSP
            MOV  A,@R0
            JZ   J_DEF
            MOV  R1,#XBUF
            MOV  R3,#14
            MOV  A,#0FFh
J4:         MOV  @R1,A
            INC  R1
            DJNZ R3,J4
            MOV  R1,#XBUF
            MOV  R3,#14
J5:         MOV  A,@R0
            JZ   J6
            MOV  @R1,A
            INC  R0
            INC  R1
            DJNZ R3,J5
J6:         MOV  A,A1L
            MOV  B,#14
            MUL  AB
            ADD  A,#LOW CATNAME
            MOV  DPL,A
            MOV  DPH,#HIGH CATNAME
            MOV  R0,#XBUF
            MOV  R7,#14
            CALL EEPROGI
            JC   J_ERR
            RET
J_DEF:      MOV  R0,#XBUF
            MOV  @R0,A1L
            MOV  DPTR,#CAT
            MOV  R7,#1
            CALL EEPROGI
            JC   J_ERR
            RET
J_ERR:      JMP  F_ERR2

;==============================================================================
;  @  -  relogio (RTC DS1307/DS3231 no I2C, endereco 68h)
;==============================================================================
;  @               mostra   dd/mm/20aa hh:mm:ss
;  @ hhmm          acerta a hora (segundos = 0)             ex.: @ 1045
;  @ hhmm ddmm aa  acerta hora e data                       ex.: @ 1045 1312 26
;  Os numeros sao digitados como aparecem no relogio (BCD): 1045 = 10:45.
I2RD:       MOV  R6,#8              ; le um byte em A; R5 = 1: NAK (ultimo), 0: ACK
            SETB SDA
I2R1:       SETB SCL
            CALL I2DLY
            MOV  C,SDA
            RLC  A
            CLR  SCL
            DJNZ R6,I2R1
            PUSH ACC
            MOV  A,R5
            RRC  A
            MOV  SDA,C
            SETB SCL
            CALL I2DLY
            CLR  SCL
            SETB SDA
            POP  ACC
            RET

; RTCREAD: le os 7 registros para XBUF[0..6].  C=1 se nao ha RTC
RTCREAD:    CALL I2START
            MOV  A,#0D0h
            CALL I2WR
            JC   RT_ERR
            CLR  A
            CALL I2WR
            CALL I2START
            MOV  A,#0D1h
            CALL I2WR
            MOV  R0,#XBUF
            MOV  R2,#7
RTL1:       MOV  R5,#0
            CJNE R2,#1,RTL2
            MOV  R5,#1
RTL2:       CALL I2RD
            MOV  @R0,A
            INC  R0
            DJNZ R2,RTL1
            CALL I2STOP
            CLR  C
            RET
RT_ERR:     CALL I2STOP
            SETB C
            RET

CMD_AT:     CALL RTCREAD
            JC   AT_ERR
            MOV  A,NARG
            JNZ  AT_SET
            MOV  R0,#XBUF+4
            MOV  A,@R0
            CALL PHEX
            MOV  A,#'/'
            CALL PUTC
            INC  R0
            MOV  A,@R0
            CALL PHEX
            CALL PRI
            DB   '/20',0
            INC  R0
            MOV  A,@R0
            CALL PHEX
            CALL PSPC
            MOV  R0,#XBUF+2
            MOV  A,@R0
            CALL PHEX
            MOV  A,#':'
            CALL PUTC
            DEC  R0
            MOV  A,@R0
            CALL PHEX
            MOV  A,#':'
            CALL PUTC
            DEC  R0
            MOV  A,@R0
            ANL  A,#7Fh
            JMP  PHEX
AT_SET:     MOV  R0,#XBUF
            MOV  @R0,#0             ; segundos = 0 (tambem liga o oscilador)
            INC  R0
            MOV  @R0,A1L            ; minutos
            INC  R0
            MOV  @R0,A1H            ; horas
            MOV  A,NARG
            CJNE A,#3,AT_W
            MOV  R0,#XBUF+4
            MOV  @R0,A2H            ; dia
            INC  R0
            MOV  @R0,A2L            ; mes
            INC  R0
            MOV  @R0,A3L            ; ano
AT_W:       CALL I2START
            MOV  A,#0D0h
            CALL I2WR
            CLR  A
            CALL I2WR
            MOV  R0,#XBUF
            MOV  R2,#7
AT_W1:      MOV  A,@R0
            CALL I2WR
            INC  R0
            DJNZ R2,AT_W1
            JMP  I2STOP
AT_ERR:     CALL PRI
            DB   CR,LF,'RTC nao encontrado',0
            RET

;==============================================================================
;  DISASSEMBLER  (comando U)
;==============================================================================
;  Transforma os bytes de um programa de volta em mnemonicos, ex.:
;        C000: 02 C3 8B   LJMP  0C38Bh
;  Funciona assim, instrucao por instrucao:
;    1. le o OPCODE (1o byte);
;    2. a tabela OPMN diz qual e o MNEMONICO (indice em MNTAB);
;    3. a tabela OPFM diz qual e a FORMA dos operandos (indice em FMTAB);
;       cada forma lista ate 3 tipos de operando (A, Rn, #imediato, rel...);
;    4. o tamanho da instrucao = 1 + bytes extras de cada operando (LENEX);
;    5. imprime os bytes, o mnemonico e cada operando.
;  Os 8051 tem instrucoes de 1, 2 ou 3 bytes.
;  U sempre le o espaco de CODIGO (MOVC), que e o que a CPU realmente executa.
;
;  Tipos de operando (codigos usados nas tabelas):
;   1 A   2 C   3 DPTR   4 AB   5 @A+DPTR   6 @A+PC   7 @DPTR
;   8 Rn (numero no opcode)   9 @Ri (0/1 no opcode)
;  10 #imm8   11 #imm16   12 direct (endereco de 8 bits)   13 bit   14 /bit
;  15 rel (salto relativo)   16 addr11 (AJMP/ACALL)   17 addr16 (LJMP/LCALL)
;==============================================================================
D_MN        DATA 3Ch                ; (reaproveita variaveis do XMODEM, livres aqui)
D_FM        DATA 3Dh
D_LEN       DATA 3Eh
D_OP        DATA 3Fh

; U [addr [n]] : desmonta n instrucoes (padrao 12) a partir de addr
CMD_U:      MOV  T1,#12
            MOV  A,NARG
            JZ   U1                 ; sem argumentos: continua de onde parou
            CJNE A,#2,U1
            MOV  T1,A2L
U1:         CALL  DIS1
            DJNZ T1,U1
            RET

; DIS1: desmonta UMA instrucao em A1 e avanca A1
DIS1:       CALL  CRLF
            MOV  DPH,A1H
            MOV  DPL,A1L
            CALL  PHEXW
            MOV  A,#':'
            CALL  PUTC
            CALL  PSPC
            ; ---- 1) opcode
            MOV  DPH,A1H
            MOV  DPL,A1L
            CLR  A
            MOVC A,@A+DPTR
            MOV  R0,#XBUF
            MOV  @R0,A
            MOV  D_OP,A
            MOV  DPTR,#OPMN
            MOVC A,@A+DPTR          ; 2) indice do mnemonico
            MOV  D_MN,A
            MOV  A,D_OP
            MOV  DPTR,#OPFM
            MOVC A,@A+DPTR          ; 3) indice da forma
            MOV  B,#3               ; cada forma ocupa 3 bytes em FMTAB
            MUL  AB
            ADD  A,#LOW FMTAB
            MOV  DPL,A
            MOV  A,B
            ADDC A,#HIGH FMTAB
            MOV  DPH,A
            CLR  A                  ; R5,R6,R7 = os tres tipos de operando
            MOVC A,@A+DPTR
            MOV  R5,A
            INC  DPTR
            CLR  A
            MOVC A,@A+DPTR
            MOV  R6,A
            INC  DPTR
            CLR  A
            MOVC A,@A+DPTR
            MOV  R7,A
            ; ---- 4) tamanho
            MOV  D_LEN,#1
            MOV  A,R5
            CALL  TYLEN
            MOV  A,R6
            CALL  TYLEN
            MOV  A,R7
            CALL  TYLEN
            ; ---- busca os bytes restantes da instrucao
            MOV  A,D_LEN
            DEC  A
            JZ   DL4
            MOV  R3,A
            MOV  R0,#XBUF+1
            MOV  DPH,A1H
            MOV  DPL,A1L
DL3:        INC  DPTR
            CLR  A
            MOVC A,@A+DPTR
            MOV  @R0,A
            INC  R0
            DJNZ R3,DL3
DL4:        ; ---- endereco da proxima instrucao (A2) = A1 + tamanho
            MOV  A,A1L
            ADD  A,D_LEN
            MOV  A2L,A
            MOV  A,A1H
            ADDC A,#0
            MOV  A2H,A
            ; ---- imprime os bytes (3 colunas)
            MOV  R4,D_LEN
            MOV  R0,#XBUF
            MOV  R3,#3
DL5:        MOV  A,R4
            JZ   DL6
            DEC  R4
            MOV  A,@R0
            INC  R0
            CALL  PHEX
            SJMP DL7
DL6:        CALL  PSPC
            CALL  PSPC
DL7:        CALL  PSPC
            DJNZ R3,DL5
            CALL  PSPC
            ; ---- mnemonico (5 letras)
            MOV  A,D_MN
            MOV  B,#5
            MUL  AB
            ADD  A,#LOW MNTAB
            MOV  DPL,A
            MOV  A,B
            ADDC A,#HIGH MNTAB
            MOV  DPH,A
            MOV  R3,#5
DL8:        CLR  A
            MOVC A,@A+DPTR
            CALL  PUTC
            INC  DPTR
            DJNZ R3,DL8
            CALL  PSPC
            ; ---- operandos
            MOV  A,D_OP             ; MOV direct,direct (85h) guarda origem antes de destino
            CJNE A,#85h,DL9         ; no codigo de maquina: troca para imprimir destino,origem
            MOV  R0,#XBUF+1
            MOV  A,@R0
            INC  R0
            XCH  A,@R0
            DEC  R0
            MOV  @R0,A
DL9:        MOV  R1,#XBUF+1         ; R1 aponta para o proximo byte de operando
            MOV  A,R5
            JZ   DL_FIM
            CALL  OPER
            MOV  A,R6
            JZ   DL_FIM
            MOV  A,#','
            CALL  PUTC
            MOV  A,R6
            CALL  OPER
            MOV  A,R7
            JZ   DL_FIM
            MOV  A,#','
            CALL  PUTC
            MOV  A,R7
            CALL  OPER
DL_FIM:     MOV  A1H,A2H            ; avanca para a proxima instrucao
            MOV  A1L,A2L
            RET

; TYLEN: A = tipo de operando -> soma seus bytes extras em D_LEN
TYLEN:      MOV  DPTR,#LENEX
            MOVC A,@A+DPTR
            ADD  A,D_LEN
            MOV  D_LEN,A
            RET

; OPER: imprime um operando.  A = tipo.  R1 = proximo byte de operando (avanca).
;       Salta por uma tabela de enderecos (mesmo truque do DISPATCH).
OPER:       RL   A                  ; indice x 2 (cada entrada tem 2 bytes)
            MOV  R2,A
            MOV  DPTR,#OPJT
            MOVC A,@A+DPTR          ; byte alto do tratador
            MOV  B,A
            MOV  A,R2
            INC  A
            MOVC A,@A+DPTR          ; byte baixo
            PUSH ACC
            PUSH B
            RET

OPJT:       DW 0                    ; tipo 0 (nao usado)
            DW OP_A, OP_C, OP_DPTR, OP_AB, OP_ADPTR, OP_APC, OP_ATDPTR
            DW OP_RN, OP_RI, OP_IMM8, OP_IMM16, OP_DIR, OP_BIT, OP_NBIT
            DW OP_REL, OP_A11, OP_A16

OP_A:       MOV  A,#'A'
            JMP  PUTC
OP_C:       MOV  A,#'C'
            JMP  PUTC
OP_DPTR:    MOV  DPTR,#S_DPTR
            JMP  PRS
OP_AB:      MOV  DPTR,#S_AB
            JMP  PRS
OP_ADPTR:   MOV  DPTR,#S_ADPTR
            JMP  PRS
OP_APC:     MOV  DPTR,#S_APC
            JMP  PRS
OP_ATDPTR:  MOV  DPTR,#S_ATDPTR
            JMP  PRS
OP_RN:      MOV  A,#'R'
            CALL  PUTC
            MOV  A,D_OP
            ANL  A,#7
            ADD  A,#'0'
            JMP  PUTC
OP_RI:      MOV  A,#'@'
            CALL  PUTC
            MOV  A,#'R'
            CALL  PUTC
            MOV  A,D_OP
            ANL  A,#1
            ADD  A,#'0'
            JMP  PUTC
OP_IMM8:    MOV  A,#'#'
            CALL  PUTC
            MOV  A,@R1
            INC  R1
            JMP  PNUM8
OP_IMM16:   MOV  A,#'#'
            CALL  PUTC
OP_W16:     MOV  A,@R1              ; palavra de 16 bits: alto primeiro
            INC  R1
            MOV  DPH,A
            MOV  A,@R1
            INC  R1
            MOV  DPL,A
            JMP  PNUM16
OP_A16:     SJMP OP_W16
OP_DIR:     MOV  A,@R1
            INC  R1
            JMP  PDIR
OP_NBIT:    MOV  A,#'/'
            CALL  PUTC
OP_BIT:     MOV  A,@R1
            INC  R1
            PUSH ACC                ; guarda o numero do bit
            JB   ACC.7,OB1
            RR   A                  ; bit < 80h: byte = 20h + bit/8
            RR   A
            RR   A
            ANL  A,#1Fh
            ADD  A,#20h
            SJMP OB2
OB1:        ANL  A,#0F8h            ; bit >= 80h: byte (SFR) = bit com 3 bits baixos zerados
OB2:        CALL  PDIR              ; nome do SFR ou numero hexa
            MOV  A,#'.'
            CALL  PUTC
            POP  ACC
            ANL  A,#7
            ADD  A,#'0'
            JMP  PUTC
OP_REL:     MOV  A,@R1              ; destino = A2 (proxima instrucao) + rel com sinal
            INC  R1
            MOV  R2,A
            RLC  A                  ; C = bit de sinal do deslocamento
            SUBB A,ACC              ; A = 00h (positivo) ou FFh (negativo): extensao de sinal
            MOV  R3,A
            MOV  A,R2
            ADD  A,A2L              ; soma 16 bits: A2 + deslocamento estendido
            MOV  DPL,A
            MOV  A,R3
            ADDC A,A2H
            MOV  DPH,A
            JMP  PNUM16
OP_A11:     MOV  A,@R1              ; endereco = (A2 & F800h) | (opcode>>5)<<8 | byte
            INC  R1
            MOV  DPL,A
            MOV  A,D_OP
            SWAP A
            RR   A
            ANL  A,#07h             ; os 3 bits altos do opcode
            MOV  R2,A
            MOV  A,A2H
            ANL  A,#0F8h
            ORL  A,R2
            MOV  DPH,A
            JMP  PNUM16

; PNUM8: imprime A como constante de montador: 0A5h, 12h  (zero na frente se letra)
PNUM8:      PUSH ACC
            ADD  A,#60h             ; A >= A0h ?  (vai-um se sim)
            JNC  PN8A
            MOV  A,#'0'
            CALL  PUTC
PN8A:       POP  ACC
            CALL  PHEX
            MOV  A,#'h'
            JMP  PUTC
; PNUM16: idem para DPTR
PNUM16:     MOV  A,DPH
            ADD  A,#60h
            JNC  PN16A
            MOV  A,#'0'
            CALL  PUTC
PN16A:      CALL  PHEXW
            MOV  A,#'h'
            JMP  PUTC

; PDIR: imprime um endereco "direct": nome do SFR (P1, ACC, TMOD...) se houver
PDIR:       MOV  R2,A
            JNB  ACC.7,PD_NUM       ; < 80h: RAM interna, so numero
            MOV  DPTR,#SFRTAB
PD1:        CLR  A
            MOVC A,@A+DPTR
            JZ   PD_NUM2            ; fim da tabela
            XRL  A,R2
            JZ   PD2
PD1B:       INC  DPTR               ; pula o nome ate o terminador 0
            CLR  A
            MOVC A,@A+DPTR
            JNZ  PD1B
            INC  DPTR
            SJMP PD1
PD2:        INC  DPTR               ; achou: imprime o nome
            JMP  PRS
PD_NUM2:    MOV  A,R2
PD_NUM:     MOV  A,R2
            JMP  PNUM8

;==============================================================================
;  ASSEMBLER DE LINHA  (comando A)
;==============================================================================
;  Faz o caminho inverso do disassembler: voce digita "MOV A,#12h" e o monitor
;  descobre os bytes (74 12) e os grava na memoria.
;  Como funciona:
;    1. le o mnemonico e acha seu indice em MNTAB;
;    2. le os operandos (ate 3) e classifica cada um (A, C, Rn, #n, numero...);
;    3. percorre os 256 opcodes procurando o que tem esse mnemonico e cujos
;       tipos de operando (FMTAB) casam com os digitados;
;    4. monta os bytes (calculando deslocamento relativo, pagina de AJMP...).
;  Regras de escrita:  todos os numeros sao HEXADECIMAIS (sufixo H opcional);
;  desvios (SJMP, JZ, LJMP...) recebem o ENDERECO de destino; bits: P1.0 ou 20h.3;
;  nomes de registradores especiais (P1, ACC, TMOD...) sao aceitos.
;  Linha vazia ou "." encerra.
;==============================================================================
PCLS        EQU 20h                 ; classe dos 3 operandos digitados (20h..22h)
PVH         EQU 23h                 ; valor (parte alta)               (23h..25h)
PVL         EQU 26h                 ; valor (parte baixa)              (26h..28h)
A_MN        DATA 29h                ; indice do mnemonico
A_N         DATA 2Ah                ; quantos operandos
A_LEN       DATA 2Bh                ; tamanho da instrucao montada
A_OP        DATA 2Ch                ; opcode escolhido
FT          EQU 2Dh                 ; tipos de operando da forma em teste (2Dh..2Fh)
OUTB        EQU XBUF+20h            ; bytes montados
MNT         EQU XBUF+30h            ; mnemonico digitado (5 letras)
CL_GEN      EQU 18                  ; classe "numero qualquer"

; A addr : monta instrucoes a partir de addr
CMD_A:      MOV  A,NARG
            JNZ  A1X
            JMP  CMD_ERRO
A1X:        CALL CRLF
            MOV  DPH,A1H
            MOV  DPL,A1L
            CALL PHEXW
            MOV  A,#':'
            CALL PUTC
            CALL PSPC
            CALL GETLINE
            MOV  R0,#LBUF
            CALL SKIPSP
            JZ   A_FIM
            CJNE A,#'.',A_MONTA
A_FIM:      RET
A_MONTA:    CALL ASM1
            JC   A_ERRO
            MOV  R2,A_LEN           ; grava os bytes montados
            MOV  R0,#OUTB
AW1:        MOV  DPH,A1H
            MOV  DPL,A1L
            MOV  A,@R0
            PUSH 00h
            PUSH 02h
            CALL WRB
            POP  02h
            POP  00h
            JC   A_ERRO
            INC  R0
            INC  A1L
            MOV  A,A1L
            JNZ  AW2
            INC  A1H
AW2:        DJNZ R2,AW1
            SJMP A1X
A_ERRO:     MOV  A,#'?'
            CALL PUTC
            SJMP A1X

; ISALNUM: C=0 se A e letra maiuscula ou digito (A preservado)
ISALNUM:    PUSH ACC
            CLR  C
            SUBB A,#'0'
            JC   IA_NO
            CJNE A,#10,IA1
IA1:        JC   IA_YES
            CLR  C
            SUBB A,#17              ; 'A' - '0'
            JC   IA_NO
            CJNE A,#26,IA2
IA2:        JNC  IA_NO
IA_YES:     POP  ACC
            CLR  C
            RET
IA_NO:      POP  ACC
            SETB C
            RET

; MATCHS: compara a string em codigo (DPTR, termina em 0) com a linha (R0).
;         C=0 se casar e a palavra terminar ali; R0 so avanca se casar.
MATCHS:     MOV  A,R0
            MOV  R4,A
MS1:        CLR  A
            MOVC A,@A+DPTR
            JZ   MS_END
            XRL  A,@R0
            JNZ  MS_FAIL
            INC  R0
            INC  DPTR
            SJMP MS1
MS_END:     MOV  A,@R0
            CALL ISALNUM
            JNC  MS_FAIL            ; ainda e letra/digito: era so o comeco de outra palavra
            CLR  C
            RET
MS_FAIL:    MOV  A,R4
            MOV  R0,A
            SETB C
            RET

; ASM1: monta a linha que esta em R0.  Saida: OUTB.., A_LEN.  C=1 se erro.
ASM1:       ; ---- 1) mnemonico
            MOV  R1,#MNT
            MOV  R3,#5
AM1:        MOV  A,@R0
            CALL ISALNUM
            JC   AM2
            MOV  A,R3
            JZ   AM_ERR             ; mais de 5 letras
            MOV  A,@R0
            MOV  @R1,A
            INC  R1
            INC  R0
            DEC  R3
            SJMP AM1
AM2:        CJNE R3,#5,AM2A         ; nenhuma letra?
AM_ERR:     SETB C
            RET
AM2A:       MOV  A,R3
            JZ   AM2C
AM2B:       MOV  @R1,#' '           ; completa com espacos
            INC  R1
            DJNZ R3,AM2B
AM2C:       MOV  R2,#0
            MOV  DPTR,#MNTAB
AM3:        MOV  R1,#MNT
            MOV  R3,#5
            PUSH DPL
            PUSH DPH
AM4:        CLR  A
            MOVC A,@A+DPTR
            XRL  A,@R1
            JNZ  AM5
            INC  DPTR
            INC  R1
            DJNZ R3,AM4
            POP  DPH
            POP  DPL
            MOV  A_MN,R2            ; achou o mnemonico
            SJMP AM6
AM5:        POP  DPH
            POP  DPL
            MOV  A,DPL
            ADD  A,#5
            MOV  DPL,A
            JNC  AM5A
            INC  DPH
AM5A:       INC  R2
            CJNE R2,#45,AM3
            SJMP AM_ERR             ; mnemonico desconhecido
            ; ---- 2) operandos
AM6:        MOV  A_N,#0
AM7:        CALL SKIPSP
            JZ   AM_ACABOU
            MOV  A,A_N
            CJNE A,#3,AM7A
            SJMP AM_ERR             ; operandos demais
AM7A:       CALL POPAR              ; A = classe, DPTR = valor
            JC   AM_ERR
            MOV  R2,A
            MOV  A,#PCLS
            ADD  A,A_N
            MOV  R1,A
            MOV  A,R2
            MOV  @R1,A
            MOV  A,#PVH
            ADD  A,A_N
            MOV  R1,A
            MOV  @R1,DPH
            MOV  A,#PVL
            ADD  A,A_N
            MOV  R1,A
            MOV  @R1,DPL
            INC  A_N
AM7B:       MOV  A,@R0              ; pula so espacos (SKIPSP tambem pularia a virgula)
            CJNE A,#' ',AM7C
            INC  R0
            SJMP AM7B
AM7C:       CJNE A,#',',AM8
            INC  R0
            SJMP AM7
AM8:        JNZ  AM_ERR             ; lixo depois do operando
AM_ACABOU:  ; ---- 3) procura o opcode
            MOV  R2,#0
AM10:       MOV  A,R2
            MOV  DPTR,#OPMN
            MOVC A,@A+DPTR
            XRL  A,A_MN
            JNZ  AM_PROX
            MOV  A,R2
            CALL FORMOF             ; R5,R6,R7 = tipos desta forma
            MOV  FT,R5              ; guarda em variaveis (os registradores serao usados)
            MOV  FT+1,R6
            MOV  FT+2,R7
            MOV  R3,#0              ; compara operando por operando
AM11:       MOV  A,R3
            ADD  A,#FT
            MOV  R1,A
            MOV  A,@R1
            MOV  R4,A               ; tipo da forma
            MOV  A,R3
            CLR  C
            SUBB A,A_N
            JC   AM12
            MOV  R5,#0              ; nao foi digitado: classe 0
            SJMP AM13
AM12:       MOV  A,#PCLS
            ADD  A,R3
            MOV  R1,A
            MOV  A,@R1
            MOV  R5,A
AM13:       CALL TYOK               ; tipo e classe combinam?
            JC   AM_PROX2
            INC  R3
            CJNE R3,#3,AM11
            ; todos combinaram: este e o opcode (R2)
            MOV  A,R2
            MOV  A_OP,A
            JMP  AM_EMIT
AM_PROX2:
AM_PROX:    INC  R2
            CJNE R2,#0,AM10         ; (R2 volta a 0 ao passar de FFh)
            SJMP AM_ERR2
AM_ERR2:    SETB C
            RET

; FORMOF: A = opcode -> R5,R6,R7 = tipos de operando da forma
FORMOF:     MOV  DPTR,#OPFM
            MOVC A,@A+DPTR
            MOV  B,#3
            MUL  AB
            ADD  A,#LOW FMTAB
            MOV  DPL,A
            MOV  A,B
            ADDC A,#HIGH FMTAB
            MOV  DPH,A
            CLR  A
            MOVC A,@A+DPTR
            MOV  R5,A
            INC  DPTR
            CLR  A
            MOVC A,@A+DPTR
            MOV  R6,A
            INC  DPTR
            CLR  A
            MOVC A,@A+DPTR
            MOV  R7,A
            RET

; TYOK: R4 = tipo exigido pela forma, R5 = classe digitada, R3 = indice do operando,
;       R2 = opcode.  C=0 se combinam (inclusive os bits do proprio opcode).
TYOK:       MOV  A,R4
            XRL  A,R5
            JZ   TY_IGUAL
            MOV  A,R5
            CJNE A,#10,TY1          ; #imediato serve para imm8 e imm16
            MOV  A,R4
            CJNE A,#11,TY_NO
            SJMP TY_OK
TY1:        CJNE A,#CL_GEN,TY_NO    ; numero qualquer serve para direct, bit, rel, addr11/16
            MOV  A,R4
            CJNE A,#12,TY2
            SJMP TY_OK
TY2:        CJNE A,#13,TY3
            SJMP TY_OK
TY3:        CJNE A,#15,TY4
            SJMP TY_OK
TY4:        CJNE A,#16,TY5
            SJMP TY_CHK
TY5:        CJNE A,#17,TY_NO
            SJMP TY_OK
TY_IGUAL:   MOV  A,R4
            CJNE A,#8,TY6           ; Rn: numero do registrador esta no opcode
            MOV  A,R2
            ANL  A,#7
            SJMP TY_CMPV
TY6:        CJNE A,#9,TY_OK         ; @Ri: bit 0 do opcode
            MOV  A,R2
            ANL  A,#1
TY_CMPV:    MOV  R6,A               ; (R6 so e usado depois de FORMOF ja ter sido consumido)
            MOV  A,#PVL
            ADD  A,R3
            MOV  R1,A
            MOV  A,@R1
            XRL  A,R6
            JNZ  TY_NO
TY_OK:      CLR  C
            RET
TY_CHK:     MOV  A,R2               ; AJMP/ACALL: bits 7-5 do opcode = bits 10-8 do destino
            SWAP A
            RR   A
            ANL  A,#7
            MOV  R6,A
            MOV  A,#PVH
            ADD  A,R3
            MOV  R1,A
            MOV  A,@R1
            ANL  A,#7
            XRL  A,R6
            JNZ  TY_NO
            SJMP TY_OK
TY_NO:      SETB C
            RET

; ---- 4) monta os bytes -----------------------------------------------------
AM_EMIT:    MOV  A_LEN,#1           ; tamanho = 1 + bytes extras de cada operando
            MOV  R3,#0
AE1:        MOV  A,#FT
            ADD  A,R3
            MOV  R1,A
            MOV  A,@R1
            MOV  DPTR,#LENEX
            MOVC A,@A+DPTR
            ADD  A,A_LEN
            MOV  A_LEN,A
            INC  R3
            CJNE R3,#3,AE1
            MOV  R0,#OUTB
            MOV  A,A_OP
            MOV  @R0,A
            INC  R0
            MOV  A,A1L              ; A2 = endereco da proxima instrucao
            ADD  A,A_LEN
            MOV  A2L,A
            MOV  A,A1H
            ADDC A,#0
            MOV  A2H,A
            MOV  R3,#0
AE2:        MOV  A,#FT
            ADD  A,R3
            MOV  R1,A
            MOV  A,@R1
            MOV  R4,A               ; tipo
            MOV  A,#PVH
            ADD  A,R3
            MOV  R1,A
            MOV  A,@R1
            MOV  R5,A               ; valor alto
            MOV  A,#PVL
            ADD  A,R3
            MOV  R1,A
            MOV  A,@R1
            MOV  R6,A               ; valor baixo
            MOV  A,R4
            CJNE A,#10,AE3
            SJMP AE_LO
AE3:        CJNE A,#12,AE4
            SJMP AE_LO
AE4:        CJNE A,#13,AE5
            SJMP AE_LO
AE5:        CJNE A,#14,AE6
            SJMP AE_LO
AE6:        CJNE A,#11,AE7
            SJMP AE_HL
AE7:        CJNE A,#17,AE8
            SJMP AE_HL
AE8:        CJNE A,#15,AE9
            SJMP AE_REL
AE9:        CJNE A,#16,AE_NEXT
            ; AJMP/ACALL: o destino deve estar na mesma pagina de 2 KB
            MOV  A,R5
            XRL  A,A2H
            ANL  A,#0F8h
            JNZ  AM_ERR3
AE_LO:      MOV  A,R6
            MOV  @R0,A
            INC  R0
            SJMP AE_NEXT
AE_HL:      MOV  A,R5
            MOV  @R0,A
            INC  R0
            SJMP AE_LO
AE_REL:     MOV  A,R6               ; deslocamento = destino - proxima instrucao
            CLR  C
            SUBB A,A2L
            MOV  R6,A
            MOV  A,R5
            SUBB A,A2H
            MOV  R5,A
            JZ   AR1                ; alto = 00h: so serve se baixo < 80h
            CJNE A,#0FFh,AM_ERR3    ; alto = FFh: so serve se baixo >= 80h
            MOV  A,R6
            JNB  ACC.7,AM_ERR3
            SJMP AE_LO
AR1:        MOV  A,R6
            JB   ACC.7,AM_ERR3
            SJMP AE_LO
AE_NEXT:    INC  R3
            CJNE R3,#3,AE2
            MOV  A,A_OP             ; MOV direct,direct: no codigo de maquina a origem vem antes
            CJNE A,#85h,AE_END
            MOV  R0,#OUTB+1
            MOV  A,@R0
            INC  R0
            XCH  A,@R0
            DEC  R0
            MOV  @R0,A
AE_END:     CLR  C
            RET
AM_ERR3:    SETB C
            RET

; ---- POPAR: le UM operando da linha (R0).  Devolve A = classe, DPTR = valor.
;      Classes: 1 A, 2 C, 3 DPTR, 4 AB, 5 @A+DPTR, 6 @A+PC, 7 @DPTR, 8 Rn, 9 @Ri,
;               10 #imediato, 14 /bit, 18 numero qualquer (direct, bit, endereco)
POPAR:      MOV  A,@R0
            CJNE A,#'#',PO1
            INC  R0
            CALL PGEN
            JC   PO_ERRA
            MOV  A,#10
            RET
PO_ERRA:    SETB C
            RET
PO1:        CJNE A,#'/',PO2
            INC  R0
            CALL PGEN
            JC   PO_ERRA
            MOV  A,#14
            RET
PO_OKT:     JMP  PO_OKV
PO2:        CJNE A,#'@',PO3
            MOV  DPTR,#S_ADPTR
            CALL MATCHS
            MOV  A,#5
            JNC  PO_OKT
            MOV  DPTR,#S_APC
            CALL MATCHS
            MOV  A,#6
            JNC  PO_OKT
            MOV  DPTR,#S_ATDPTR
            CALL MATCHS
            MOV  A,#7
            JNC  PO_OKT
            INC  R0                 ; @R0 ou @R1
            MOV  A,@R0
            CJNE A,#'R',PO_ERR
            INC  R0
            MOV  A,@R0
            CLR  C
            SUBB A,#'0'
            JC   PO_ERR
            CJNE A,#2,PO2B
PO2B:       JNC  PO_ERR
            INC  R0
            MOV  DPL,A
            MOV  DPH,#0
            MOV  A,#9
            CLR  C
            RET
PO3:        MOV  DPTR,#S_A1         ; registradores e palavras reservadas
            CALL MATCHS
            MOV  A,#1
            JNC  PO_OKT
            MOV  DPTR,#S_C1
            CALL MATCHS
            MOV  A,#2
            JNC  PO_OKT
            MOV  DPTR,#S_AB
            CALL MATCHS
            MOV  A,#4
            JNC  PO_OKT
            MOV  DPTR,#S_DPTR
            CALL MATCHS
            MOV  A,#3
            JNC  PO_OKT
            MOV  A,@R0              ; R0..R7 ?
            CJNE A,#'R',PO4
            MOV  A,R0
            MOV  R2,A               ; guarda R0 para desfazer
            INC  R0
            MOV  A,@R0
            CLR  C
            SUBB A,#'0'
            JC   PO3F
            CJNE A,#8,PO3A
PO3A:       JNC  PO3F
            MOV  R3,A
            INC  R0
            MOV  A,@R0
            CALL ISALNUM
            JNC  PO3F               ; "R10", "RCAP2L"... nao e registrador
            MOV  A,R3
            MOV  DPL,A
            MOV  DPH,#0
            MOV  A,#8
            CLR  C
            RET
PO3F:       MOV  A,R2
            MOV  R0,A
PO4:        CALL PGEN
            JC   PO_ERR
            MOV  A,#CL_GEN
            RET
PO_OKV:     MOV  DPTR,#0            ; classe sem valor
            CLR  C
            RET
PO_ERR:     SETB C
            RET

; ---- PGEN: le um valor: nome de SFR ou numero hexa, com ".bit" opcional.
;      Devolve DPTR = valor (C=1 se invalido).
PGEN:       MOV  DPTR,#SFRTAB
SN1:        CLR  A
            MOVC A,@A+DPTR
            JZ   SN_NUM             ; fim da tabela: tenta numero
            MOV  R7,A               ; endereco do SFR
            INC  DPTR
            PUSH DPL
            PUSH DPH
            CALL MATCHS
            POP  DPH
            POP  DPL
            JNC  SN_YES
SN2:        CLR  A                  ; pula o nome ate o 0
            MOVC A,@A+DPTR
            INC  DPTR
            JNZ  SN2
            SJMP SN1
SN_YES:     MOV  DPL,R7
            MOV  DPH,#0
            SJMP PBIT
SN_NUM:     CALL GETNUM
            JC   PG_ERR
            MOV  A,@R0              ; sufixo H opcional
            CJNE A,#'H',PBIT
            INC  R0
PBIT:       MOV  A,@R0              ; ".n" transforma byte.bit em endereco de bit
            CJNE A,#'.',PB9
            INC  R0
            MOV  A,@R0
            CALL HEXVAL
            JC   PG_ERR
            CJNE A,#8,PB1
PB1:        JNC  PG_ERR
            INC  R0
            MOV  R2,A               ; numero do bit
            MOV  A,DPL
            JB   ACC.7,PB_SFR
            CLR  C                  ; RAM: 20h..2Fh -> bits 00h..7Fh
            SUBB A,#20h
            JC   PG_ERR
            CJNE A,#10h,PB2
PB2:        JNC  PG_ERR
            RL   A
            RL   A
            RL   A
            ORL  A,R2
            MOV  DPL,A
            SJMP PB9
PB_SFR:     ANL  A,#7               ; SFR: precisa ser multiplo de 8
            JNZ  PG_ERR
            MOV  A,DPL
            ORL  A,R2
            MOV  DPL,A
PB9:        CLR  C
            RET

PG_ERR:     SETB C
            RET

S_A1:       DB 'A',0
S_C1:       DB 'C',0

;==============================================================================
;  TABELAS DO DISASSEMBLER / ASSEMBLER  (geradas da tabela oficial do MCS-51)
;==============================================================================
; OPMN: para cada um dos 256 opcodes, o numero do mnemonico em MNTAB.
OPMN:
            DB 0,1,2,3,4,4,4,4,4,4,4,4,4,4,4,4    ; 00-0F: NOP AJMP LJMP RR INC INC INC INC INC INC INC INC INC INC INC INC
            DB 5,6,7,8,9,9,9,9,9,9,9,9,9,9,9,9    ; 10-1F: JBC ACALL LCALL RRC DEC DEC DEC DEC DEC DEC DEC DEC DEC DEC DEC DEC
            DB 10,1,11,12,13,13,13,13,13,13,13,13,13,13,13,13    ; 20-2F: JB AJMP RET RL ADD ADD ADD ADD ADD ADD ADD ADD ADD ADD ADD ADD
            DB 14,6,15,16,17,17,17,17,17,17,17,17,17,17,17,17    ; 30-3F: JNB ACALL RETI RLC ADDC ADDC ADDC ADDC ADDC ADDC ADDC ADDC ADDC ADDC ADDC ADDC
            DB 18,1,19,19,19,19,19,19,19,19,19,19,19,19,19,19    ; 40-4F: JC AJMP ORL ORL ORL ORL ORL ORL ORL ORL ORL ORL ORL ORL ORL ORL
            DB 20,6,21,21,21,21,21,21,21,21,21,21,21,21,21,21    ; 50-5F: JNC ACALL ANL ANL ANL ANL ANL ANL ANL ANL ANL ANL ANL ANL ANL ANL
            DB 22,1,23,23,23,23,23,23,23,23,23,23,23,23,23,23    ; 60-6F: JZ AJMP XRL XRL XRL XRL XRL XRL XRL XRL XRL XRL XRL XRL XRL XRL
            DB 24,6,19,25,26,26,26,26,26,26,26,26,26,26,26,26    ; 70-7F: JNZ ACALL ORL JMP MOV MOV MOV MOV MOV MOV MOV MOV MOV MOV MOV MOV
            DB 27,1,21,28,29,26,26,26,26,26,26,26,26,26,26,26    ; 80-8F: SJMP AJMP ANL MOVC DIV MOV MOV MOV MOV MOV MOV MOV MOV MOV MOV MOV
            DB 26,6,26,28,30,30,30,30,30,30,30,30,30,30,30,30    ; 90-9F: MOV ACALL MOV MOVC SUBB SUBB SUBB SUBB SUBB SUBB SUBB SUBB SUBB SUBB SUBB SUBB
            DB 19,1,26,4,31,32,26,26,26,26,26,26,26,26,26,26    ; A0-AF: ORL AJMP MOV INC MUL ??? MOV MOV MOV MOV MOV MOV MOV MOV MOV MOV
            DB 21,6,33,33,34,34,34,34,34,34,34,34,34,34,34,34    ; B0-BF: ANL ACALL CPL CPL CJNE CJNE CJNE CJNE CJNE CJNE CJNE CJNE CJNE CJNE CJNE CJNE
            DB 35,1,36,36,37,38,38,38,38,38,38,38,38,38,38,38    ; C0-CF: PUSH AJMP CLR CLR SWAP XCH XCH XCH XCH XCH XCH XCH XCH XCH XCH XCH
            DB 39,6,40,40,41,42,43,43,42,42,42,42,42,42,42,42    ; D0-DF: POP ACALL SETB SETB DA DJNZ XCHD XCHD DJNZ DJNZ DJNZ DJNZ DJNZ DJNZ DJNZ DJNZ
            DB 44,1,44,44,36,26,26,26,26,26,26,26,26,26,26,26    ; E0-EF: MOVX AJMP MOVX MOVX CLR MOV MOV MOV MOV MOV MOV MOV MOV MOV MOV MOV
            DB 44,6,44,44,33,26,26,26,26,26,26,26,26,26,26,26    ; F0-FF: MOVX ACALL MOVX MOVX CPL MOV MOV MOV MOV MOV MOV MOV MOV MOV MOV MOV
; OPFM: para cada opcode, o numero da forma de operandos em FMTAB.
OPFM:
            DB 0,1,2,3,3,4,5,5,6,6,6,6,6,6,6,6    ; 00-0F
            DB 7,1,2,3,3,4,5,5,6,6,6,6,6,6,6,6    ; 10-1F
            DB 7,1,0,3,8,9,10,10,11,11,11,11,11,11,11,11    ; 20-2F
            DB 7,1,0,3,8,9,10,10,11,11,11,11,11,11,11,11    ; 30-3F
            DB 12,1,13,14,8,9,10,10,11,11,11,11,11,11,11,11    ; 40-4F
            DB 12,1,13,14,8,9,10,10,11,11,11,11,11,11,11,11    ; 50-5F
            DB 12,1,13,14,8,9,10,10,11,11,11,11,11,11,11,11    ; 60-6F
            DB 12,1,15,16,8,14,17,17,18,18,18,18,18,18,18,18    ; 70-7F
            DB 12,1,15,19,20,21,22,22,23,23,23,23,23,23,23,23    ; 80-8F
            DB 24,1,25,26,8,9,10,10,11,11,11,11,11,11,11,11    ; 90-9F
            DB 27,1,15,28,20,0,29,29,30,30,30,30,30,30,30,30    ; A0-AF
            DB 27,1,31,32,33,34,35,35,36,36,36,36,36,36,36,36    ; B0-BF
            DB 4,1,31,32,3,9,10,10,11,11,11,11,11,11,11,11    ; C0-CF
            DB 4,1,31,32,3,37,10,10,38,38,38,38,38,38,38,38    ; D0-DF
            DB 39,1,10,10,3,9,10,10,11,11,11,11,11,11,11,11    ; E0-EF
            DB 40,1,41,41,3,13,41,41,42,42,42,42,42,42,42,42    ; F0-FF
; FMTAB: 3 tipos de operando por forma (0 = sem operando).
FMTAB:
            DB 0,0,0    ;  0: (nenhum)
            DB 16,0,0    ;  1: a11
            DB 17,0,0    ;  2: a16
            DB 1,0,0    ;  3: A
            DB 12,0,0    ;  4: dir
            DB 9,0,0    ;  5: @Ri
            DB 8,0,0    ;  6: Rn
            DB 13,15,0    ;  7: bit,rel
            DB 1,10,0    ;  8: A,imm
            DB 1,12,0    ;  9: A,dir
            DB 1,9,0    ; 10: A,@Ri
            DB 1,8,0    ; 11: A,Rn
            DB 15,0,0    ; 12: rel
            DB 12,1,0    ; 13: dir,A
            DB 12,10,0    ; 14: dir,imm
            DB 2,13,0    ; 15: C,bit
            DB 5,0,0    ; 16: @A+DPTR
            DB 9,10,0    ; 17: @Ri,imm
            DB 8,10,0    ; 18: Rn,imm
            DB 1,6,0    ; 19: A,@A+PC
            DB 4,0,0    ; 20: AB
            DB 12,12,0    ; 21: dir,dir
            DB 12,9,0    ; 22: dir,@Ri
            DB 12,8,0    ; 23: dir,Rn
            DB 3,11,0    ; 24: DPTR,imm16
            DB 13,2,0    ; 25: bit,C
            DB 1,5,0    ; 26: A,@A+DPTR
            DB 2,14,0    ; 27: C,/bit
            DB 3,0,0    ; 28: DPTR
            DB 9,12,0    ; 29: @Ri,dir
            DB 8,12,0    ; 30: Rn,dir
            DB 13,0,0    ; 31: bit
            DB 2,0,0    ; 32: C
            DB 1,10,15    ; 33: A,imm,rel
            DB 1,12,15    ; 34: A,dir,rel
            DB 9,10,15    ; 35: @Ri,imm,rel
            DB 8,10,15    ; 36: Rn,imm,rel
            DB 12,15,0    ; 37: dir,rel
            DB 8,15,0    ; 38: Rn,rel
            DB 1,7,0    ; 39: A,@DPTR
            DB 7,1,0    ; 40: @DPTR,A
            DB 9,1,0    ; 41: @Ri,A
            DB 8,1,0    ; 42: Rn,A
; MNTAB: 45 mnemonicos de 5 letras.
MNTAB:
            DB 'NOP  '    ; 0
            DB 'AJMP '    ; 1
            DB 'LJMP '    ; 2
            DB 'RR   '    ; 3
            DB 'INC  '    ; 4
            DB 'JBC  '    ; 5
            DB 'ACALL'    ; 6
            DB 'LCALL'    ; 7
            DB 'RRC  '    ; 8
            DB 'DEC  '    ; 9
            DB 'JB   '    ; 10
            DB 'RET  '    ; 11
            DB 'RL   '    ; 12
            DB 'ADD  '    ; 13
            DB 'JNB  '    ; 14
            DB 'RETI '    ; 15
            DB 'RLC  '    ; 16
            DB 'ADDC '    ; 17
            DB 'JC   '    ; 18
            DB 'ORL  '    ; 19
            DB 'JNC  '    ; 20
            DB 'ANL  '    ; 21
            DB 'JZ   '    ; 22
            DB 'XRL  '    ; 23
            DB 'JNZ  '    ; 24
            DB 'JMP  '    ; 25
            DB 'MOV  '    ; 26
            DB 'SJMP '    ; 27
            DB 'MOVC '    ; 28
            DB 'DIV  '    ; 29
            DB 'SUBB '    ; 30
            DB 'MUL  '    ; 31
            DB '???  '    ; 32
            DB 'CPL  '    ; 33
            DB 'CJNE '    ; 34
            DB 'PUSH '    ; 35
            DB 'CLR  '    ; 36
            DB 'SWAP '    ; 37
            DB 'XCH  '    ; 38
            DB 'POP  '    ; 39
            DB 'SETB '    ; 40
            DB 'DA   '    ; 41
            DB 'DJNZ '    ; 42
            DB 'XCHD '    ; 43
            DB 'MOVX '    ; 44
; LENEX: bytes extras que cada tipo de operando ocupa depois do opcode.
LENEX:      DB 0,0,0,0,0,0,0,0,0,0,1,2,1,1,1,1,1,2
S_DPTR:     DB 'DPTR',0
S_AB:       DB 'AB',0
S_ADPTR:    DB '@A+DPTR',0
S_APC:      DB '@A+PC',0
S_ATDPTR:   DB '@DPTR',0
; SFRTAB: nomes dos registradores especiais (endereco, nome, 0).
SFRTAB:
            DB 080h,'P0',0
            DB 081h,'SP',0
            DB 082h,'DPL',0
            DB 083h,'DPH',0
            DB 087h,'PCON',0
            DB 088h,'TCON',0
            DB 089h,'TMOD',0
            DB 08Ah,'TL0',0
            DB 08Bh,'TL1',0
            DB 08Ch,'TH0',0
            DB 08Dh,'TH1',0
            DB 090h,'P1',0
            DB 098h,'SCON',0
            DB 099h,'SBUF',0
            DB 0A0h,'P2',0
            DB 0A8h,'IE',0
            DB 0B0h,'P3',0
            DB 0B8h,'IP',0
            DB 0C8h,'T2CON',0
            DB 0C9h,'T2MOD',0
            DB 0CAh,'RCAP2L',0
            DB 0CBh,'RCAP2H',0
            DB 0CCh,'TL2',0
            DB 0CDh,'TH2',0
            DB 0D0h,'PSW',0
            DB 0E0h,'ACC',0
            DB 0F0h,'B',0
            DB 0

            END
