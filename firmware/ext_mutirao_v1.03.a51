;****************************************************************************
;* EXTENSAO DO BASIC-52 PARA A PLACA MUTIRAO  (carregada no slot E000h)
;*  - I2CSTART/I2CSTOP/I2CPUT/I2CGET/RDSFR/WRSFR: de H.-J. Boehling & D. Wulf
;*    (ver cabecalho original abaixo), adaptados: barramento I2C em
;*    SDA=P1.0 e SCL=P1.1 (conector CN1, pinos I/O0 e I/O1); enderecos movidos
;*    para E000h e chamadas ao BASIC feitas em C030h.
;*  - NOVOS: RTCR/RTCW (relogio DS1307/DS3231) e LCDINIT/LCDCLS/LCDPOS/LCDCHR
;*    (LCD HD44780 com backpack PCF8574).  Veja o manual do monitor/BASIC.
;****************************************************************************
;****************************************************************************
;*                        BASIC-52 V1.31 enhancements                       *
;*          The following code enhanced BASIC-52 with new commands          *
;*               for I2C communicatin and read / write to SFR               *
;*--------------------------------------------------------------------------*
;* (C) H.-J. Boehling & D. Wulf 14.11.01                                    *
;*     http://home.arcor.de/h.boehling                                      *
;*     H-Boehling@gmx.de                                                    *
;****************************************************************************
;*
;* Four new I2C communication commands as I2C-bus master.
;*
;* The syntax to use is:
;*
;*     I2CSTART           Sends a start condition to I2C bus.
;*                        - Returns with busy, time out or status clear.  
;*     I2CSTOP            Sends a stop condition to I2C bus.
;*                        - Returns with time out or status clear.
;*     I2CPUT [byte]      Sends a byte to the I2C bus.
;*                        - Returns with time out, no acknowledge or clear.
;*     I2CGET [variable]  Reads a byte from I2C to a BASIC variable.
;*                        - Set 18H (status) to 1 to send no acknowledge:
;*                           DBY(18H) = 1 : I2CGET B : I2CSTOP : PRINT B
;*                        - Returns with time out or status clear. 
;*   
;* Register 18H is the I2C communication status register; useage is:
;*
;*     STATUS=DBY(18H)
;*      IF STATUS.AND.2=2 PRINT "Time out error!"
;*      IF STATUS.AND.4=4 PRINT "Busy error!"
;*      IF STATUS.AND.8=8 PRINT "No acknowlege error!"
;*
;*---------------------------------------------------------------------------
;*
;* Two new commands to read from or write to a special funkton register:
;*
;*     WRSFR ([address]) [byte]      Writes to a special funkton register.
;*
;*     RDSFR ([address]) [variable]  Reads from a special funkton register.
;*
;* [address] is the address of the SFR and had to be a value between 
;* 128 (080H) and 255 (0FFH).
;*
;****************************************************************************

;----- Definitions ----------------------------------------------------------

SDA		bit	P1.0                    ;I2C serial data line.
SCL		bit	P1.1                    ;I2C serial clock line.

status		equ	018H			;Communication status.

temp1		equ	11			;Temp. storage.

xbit		bit	45			;Command extension present.
 
; the following bits will be set in the status byte:

tout		equ	00000010B		;I2C time out status.
busy		equ	00000100B		;I2C bus busy status.
nack		equ	00001000B		;Slave sends no acknowledge.
						
;----------------------------------------------------------------------------
; The following code is necessary to notify the new statements to BASIC.

		org	0E002H			;5Ah at 2002h tells BASIC-52
		db	5AH			;to call 2048h (see below).
		org	0E048H			;Set bit 45 to tell BASIC-52
						;that custom commands or
		setb	xbit			;instructions have been
		ret				;added.
		org	0E070H			;Store starting address of
		mov	dptr,#vectortable	;vector table.
		ret
		org	0E078H			;Store starting address of
		mov	dptr,#tokentable	;token table.
		ret

; The old code for BASIC-52 V1.3 overwrite 2090H, but this address had to be
; used for a user reset routine! So the code now starts at here:

;===== Here starts the code for the new BASIC statements ====================

		org	0E400h			;use any available address

vectortable:					;Vector table starts here.
						;Label to branch on:
		dw	i2cstart		;I2CSTART command
		dw	i2cstop			;I2CSTOP command
		dw	i2cput			;I2CPUT command
		dw	i2cget			;I2CGET command
		dw	wrsfr			;WRSFR command
		dw	rdsfr			;RDSFR command
		dw	rtcr			;RTCR command
		dw	rtcw			;RTCW command
		dw	lcdinit			;LCDINIT command
		dw	beep			;BEEP command (no lugar do LCDCLS: so ha 12 tokens, 10H-1BH; LCDCHR 12 limpa o LCD)
		dw	lcdpos			;LCDPOS command
		dw	lcdchr			;LCDCHR command
		dw	sdsave			;SAVE "NOME"
		dw	sdload			;LOAD "NOME"
		dw	sdfiles			;FILES
		dw	sdkill			;KILL "NOME"

tokentable:					;Token table starts here.
		db	10H			;1. user defined token for
                db      'I2CSTART'              ;command name.
		db	0			;End of token indicator
		db	11H			;2.
                db      'I2CSTOP'
		db	0
		db	12H			;3.
                db      'I2CPUT'
		db	0
		db	13H			;4.
                db      'I2CGET'
		db	0
                db      14H                     ;5.
                db      'WRSFR'
		db	0
                db      15H                     ;6.
                db      'RDSFR'
		db	0
                db      16H
                db      'RTCR'
		db	0
                db      17H
                db      'RTCW'
		db	0
                db      18H
                db      'LCDINIT'
		db	0
                db      19H
                db      'BEEP'
		db	0
                db      1AH
                db      'LCDPOS'
		db	0
                db      1BH
                db      'LCDCHR'
		db	0
		db	1CH
		db	'SAVE'
		db	0
		db	1DH
		db	'LOAD'
		db	0
		db	1EH
		db	'FILES'
		db	0
		db	1FH
		db	'KILL'
		db	0

;----- The following is necessary to get no problem with variable names -----

		db	0DFH			;Dummy token.
		db	07FH			;Unused dummy char.

;----------------------------------------------------------------------------

		db	0FFH			;End of tokenlist indicator.

;----------------------------------------------------------------------------

;===== i2cstart - sends an I2C start condition to beginn communication ======

i2cstart:	call	SCLhigh			;Set SCL to high.
		mov	R7,#4			;Load time out counter.
setSDA:		setb	SDA			;Set SDA to high.
		jb	SDA,ishigh		;If not high bus is busy.
		djnz	R7,setSDA		;If not try until R7 is zero.
		orl	status,#busy		;Set busy status.
		ret				;return to BASIC.

ishigh:		clr	SDA			;Set start condition.
		anl     status,#0		;Clear I2C status.
 		ret				;return to BASIC.

;===== i2cstop - sends an I2C stop condition to end communication ===========

i2cstop:	anl 	status,#0		;Clear I2C status.
		clr	SDA			;Get SDA ready for stop.
		lcall 	SCLhigh			;Set clock for stop.
           	lcall	delay			;Delay 4 machine cycles.
		setb	SDA			;Set stop condition.
		ret				;Return to BASIC.

;===== i2cput - sends a byte from a BASIC value out to the I2C bus ==========

;----- Get value and test for 8 bit only ------------------------------------

i2cput:		mov	A,#39H			;Put value to send on
		lcall	0C030H			;argument stack.
		mov	A,#1			;change value to 16 bit
		lcall	0C030H			;integer and write to R3:R1
		cjne	R3,#0,i2cerror		;If R3 not zero	then 
						;value bigger than 0FFH.
						;8 bit integer only error.

;----- Send byte to I2C bus -------------------------------------------------

		mov	A,R1			;Load byte to send.
		mov	R6,#8			;Load bit counter
send:		clr	SCL			;Make clock low
           	lcall	delay			;Delay 4 machine cycles.
		rlc	A			;Rotate data bit to C.
		mov	SDA,C			;Put data bit on pin.
		lcall	SCLhigh		        ;Send clock.
           	lcall	delay			;Delay 4 machine cycles.
		djnz	R6,send			;Repeat until all bits sent.

;----- Read acknowledge from slave ------------------------------------------
	
		clr	SCL			;Make clock low.
           	lcall	delay			;Delay 4 machine cycles.
		setb	SDA			;Release line for acknowledge.
		lcall	SCLhigh		        ;Send clock for acknowlege.
	     	lcall	delay			;Delay 4 machine cycles.
		jnb	SDA,ackok		;Check for valid acknowledge.
		orl	status,#nack		;Set no acknowledge status.
ackok:		clr	SCL			;Finish acknowledge bit.
		ret				;Return to BASIC.

;===== i2cget - Reads one byte from I2C bus to the argument stack ===========

i2cget:		mov	R6,#8			;Load bit counter
read:		clr	SCL			;Make clock low.
              	lcall	delay			;Delay 4 machine cycles.
		lcall	SCLhigh		        ;Send clock.
	   	lcall	delay			;Delay 4 machine cycles.
		mov	C,SDA			;Get data bit from pin.
		rlc	A			;Rotate bit into result byte.
		djnz	R6,read			;Repeat until all received.

;----- Put received byte on argument stack ----------------------------------

		mov	R0,A			;Load R0 with reseived byte.
		mov	R2,#0			;Set high byte to zero.
		mov	A,#9AH			;Put byte on argument stack
		lcall	0C030H			;with BASIC funktion.

;----- Send acknowledge to slave --------------------------------------------

		clr	SCL			;Set clock low.
           	lcall	delay			;Delay 4 machine cycles.
		mov	A,status		;Load acknowledge bit
		rrc	A			;into C and
		mov	SDA,C			;send acknowledge bit.
		lcall	SCLhigh		        ;Send acknowledge clock.

;----- Set variable to received byte ----------------------------------------

		mov	A,#43H			;Set next variable to value
		ljmp	0C030H			;on argument stack and
						;return to BASIC.

;----- delay - generates a delay of 4 machine cycles ------------------------

delay:		ret				;4 cycles for CALL and RET.

;----- SCLhigh - sends SCL pin high and waits for any clock stretching ------

SCLhigh:	mov	R7,#4			;Load time out counter.
setSCL:	   	setb	SCL			;Set SCL to high.
	       	jb	SCL,quit		;If SCL actually high return.
		djnz	R7,setSCL		;If not try until R7 is zero.
		orl	status,#tout		;Set status time out.
quit:		ret

;----- error - sends an error message to the terminal -----------------------

i2cerror:	mov	A,#7			;Send CR/LF
		lcall	0C030H
		mov	R3,#high i2cerrmsg	;Set string address.
		mov	R1,#low i2cerrmsg
error:		setb	34H			;Read string from code memory.
		mov	A,#6			;Send String to
		lcall	0C030H			;terminal.
		clr	A
		ljmp	0C030H			;Back to command mode.

i2cerrmsg:      db 'ERROR: BAD I2CPUT ARGUMENT'
		db	22H			;End of text.  	

sfrerrmsg:      db 'ERROR: BAD SFR ARGUMENT'
		db	22H			;End of text.

sfrerror:	mov	A,#7			;Send CR/LF
		lcall	0C030H
		mov	R3,#high sfrerrmsg	;Set string address.
		mov	R1,#low sfrerrmsg
		sjmp	error

;===== rdsfr - read from special funtion register ==========================

rdsfr:		mov     A,#39H                  ;Put address from text to
		lcall	0C030H			;argument stack.

		mov	A,#1			;change value to 16 bit
		lcall	0C030H			;integer and write to R3:R1

		cjne	R3,#0,sfrerror		;If R3 not zero	then error.
		mov	A,R1			;Address to Acc.
		jnb	Acc.7,sfrerror		;If address less then 80H! 
		mov	R4,A			;Address to R4.

		mov	DPL,#low sfrgettab	;Set DPTR to jump
		mov	DPH,#high sfrgettab	;table.
		call	do_sfr			;Read SFR.

		mov	R0,A			;Load R0 with SFR byte.
		mov	R2,#0			;Set high byte to zero.
		mov	A,#9AH			;Put byte on argument stack
		lcall	0C030H

;----- Set variable to SFR byte ---------------------------------------------

		mov	A,#43H			;Set next variable to value
		ljmp	0C030H			;on argument stack and
						;return to BASIC.

;===== wrsfr - write to special funtion register ============================

wrsfr:		mov     A,#39H                  ;Put address from text to
		lcall	0C030H			;argument stack.

		mov	A,#1			;change value to 16 bit
		lcall	0C030H			;integer and write to R3:R1
		cjne	R3,#0,sfrerror		;If R3 not zero	then error
		mov	A,R1			;or
		jnb	Acc.7,sfrerror		;if address less then 80H! 
		mov	temp1,R1		;Save address.

		mov	A,#39H			;Put value to write on
		lcall	0C030H			;argument stack.

		mov	A,#1			;change value to 16 bit
		lcall	0C030H			;integer and write to R3:R1
		cjne	R3,#0,sfrerror		;If R3 not zero	then 
						;8 bit integer only error.
		mov	DPL,#low sfrputtab	;Set DPTR to jump
		mov	DPH,#high sfrputtab	;table.
		mov	R4,temp1		;Address to write to R4.

;----- do_sfr - read from or wright to SFR ----------------------------------

;----- Calculate the jump ---------------------------------------------------

do_sfr:		mov	A,R4			;Address to Acc
		add	A,#80H
		mov	R4,A
		mov	R0,#0
		add	A,ACC			;*2
		xch	A,R0
		addc	A,ACC			;carry
		xch	A,R0
		add	A,ACC			;*4
		xch	A,R0
		addc	A,ACC			;carry
                xch     A,R0

;----- Load DPTR with offset and jump ---------------------------------------

                add     A,DPL
		mov	DPL,A
		mov	A,R0
		addc	A,DPH
		mov	DPH,A
		mov	A,R4
		jmp	@A+DPTR			;Jump into table.

;----- The direct addressing table ------------------------------------------

sfrputtab:	mov	128,R1
sfrgettab:	mov	A,128
		ret
		mov	129,R1
		mov	A,129
		ret
		mov	130,R1
		mov	A,130
		ret
		mov	131,R1
		mov	A,131
		ret
		mov	132,R1
		mov	A,132
		ret
		mov	133,R1
		mov	A,133
		ret
		mov	134,R1
		mov	A,134
		ret
		mov	135,R1
		mov	A,135
		ret
		mov	136,R1
		mov	A,136
		ret
		mov	137,R1
		mov	A,137
		ret
		mov	138,R1
		mov	A,138
		ret
		mov	139,R1
		mov	A,139
		ret
		mov	140,R1
		mov	A,140
		ret
		mov	141,R1
		mov	A,141
		ret
		mov	142,R1
		mov	A,142
		ret
		mov	143,R1
		mov	A,143
		ret
		mov	144,R1
		mov	A,144
		ret
		mov	145,R1
		mov	A,145
		ret
		mov	146,R1
		mov	A,146
		ret
		mov	147,R1
		mov	A,147
		ret
		mov	148,R1
		mov	A,148
		ret
		mov	149,R1
		mov	A,149
		ret
		mov	150,R1
		mov	A,150
		ret
		mov	151,R1
		mov	A,151
		ret
		mov	152,R1
		mov	A,152
		ret
		mov	153,R1
		mov	A,153
		ret
		mov	154,R1
		mov	A,154
		ret
		mov	155,R1
		mov	A,155
		ret
		mov	156,R1
		mov	A,156
		ret
		mov	157,R1
		mov	A,157
		ret
		mov	158,R1
		mov	A,158
		ret
		mov	159,R1
		mov	A,159
		ret
		mov	160,R1
		mov	A,160
		ret
		mov	161,R1
		mov	A,161
		ret
		mov	162,R1
		mov	A,162
		ret
		mov	163,R1
		mov	A,163
		ret
		mov	164,R1
		mov	A,164
		ret
		mov	165,R1
		mov	A,165
		ret
		mov	166,R1
		mov	A,166
		ret
		mov	167,R1
		mov	A,167
		ret
		mov	168,R1
		mov	A,168
		ret
		mov	169,R1
		mov	A,169
		ret
		mov	170,R1
		mov	A,170
		ret
		mov	171,R1
		mov	A,171
		ret
		mov	172,R1
		mov	A,172
		ret
		mov	173,R1
		mov	A,173
		ret
		mov	174,R1
		mov	A,174
		ret
		mov	175,R1
		mov	A,175
		ret
		mov	176,R1
		mov	A,176
		ret
		mov	177,R1
		mov	A,177
		ret
		mov	178,R1
		mov	A,178
		ret
		mov	179,R1
		mov	A,179
		ret
		mov	180,R1
		mov	A,180
		ret
		mov	181,R1
		mov	A,181
		ret
		mov	182,R1
		mov	A,182
		ret
		mov	183,R1
		mov	A,183
		ret
		mov	184,R1
		mov	A,184
		ret
		mov	185,R1
		mov	A,185
		ret
		mov	186,R1
		mov	A,186
		ret
		mov	187,R1
		mov	A,187
		ret
		mov	188,R1
		mov	A,188
		ret
		mov	189,R1
		mov	A,189
		ret
		mov	190,R1
		mov	A,190
		ret
		mov	191,R1
		mov	A,191
		ret
		mov	192,R1
		mov	A,192
		ret
		mov	193,R1
		mov	A,193
		ret
		mov	194,R1
		mov	A,194
		ret
		mov	195,R1
		mov	A,195
		ret
		mov	196,R1
		mov	A,196
		ret
		mov	197,R1
		mov	A,197
		ret
		mov	198,R1
		mov	A,198
		ret
		mov	199,R1
		mov	A,199
		ret
		mov	200,R1
		mov	A,200
		ret
		mov	201,R1
		mov	A,201
		ret
		mov	202,R1
		mov	A,202
		ret
		mov	203,R1
		mov	A,203
		ret
		mov	204,R1
		mov	A,204
		ret
		mov	205,R1
		mov	A,205
		ret
		mov	206,R1
		mov	A,206
		ret
		mov	207,R1
		mov	A,207
		ret
		mov	208,R1
		mov	A,208
		ret
		mov	209,R1
		mov	A,209
		ret
		mov	210,R1
		mov	A,210
		ret
		mov	211,R1
		mov	A,211
		ret
		mov	212,R1
		mov	A,212
		ret
		mov	213,R1
		mov	A,213
		ret
		mov	214,R1
		mov	A,214
		ret
		mov	215,R1
		mov	A,215
		ret
		mov	216,R1
		mov	A,216
		ret
		mov	217,R1
		mov	A,217
		ret
		mov	218,R1
		mov	A,218
		ret
		mov	219,R1
		mov	A,219
		ret
		mov	220,R1
		mov	A,220
		ret
		mov	221,R1
		mov	A,221
		ret
		mov	222,R1
		mov	A,222
		ret
		mov	223,R1
		mov	A,223
		ret
		mov	224,R1
		mov	A,224
		ret
		mov	225,R1
		mov	A,225
		ret
		mov	226,R1
		mov	A,226
		ret
		mov	227,R1
		mov	A,227
		ret
		mov	228,R1
		mov	A,228
		ret
		mov	229,R1
		mov	A,229
		ret
		mov	230,R1
		mov	A,230
		ret
		mov	231,R1
		mov	A,231
		ret
		mov	232,R1
		mov	A,232
		ret
		mov	233,R1
		mov	A,233
		ret
		mov	234,R1
		mov	A,234
		ret
		mov	235,R1
		mov	A,235
		ret
		mov	236,R1
		mov	A,236
		ret
		mov	237,R1
		mov	A,237
		ret
		mov	238,R1
		mov	A,238
		ret
		mov	239,R1
		mov	A,239
		ret
		mov	240,R1
		mov	A,240
		ret
		mov	241,R1
		mov	A,241
		ret
		mov	242,R1
		mov	A,242
		ret
		mov	243,R1
		mov	A,243
		ret
		mov	244,R1
		mov	A,244
		ret
		mov	245,R1
		mov	A,245
		ret
		mov	246,R1
		mov	A,246
		ret
		mov	247,R1
		mov	A,247
		ret
		mov	248,R1
		mov	A,248
		ret
		mov	249,R1
		mov	A,249
		ret
		mov	250,R1
		mov	A,250
		ret
		mov	251,R1
		mov	A,251
		ret
		mov	252,R1
		mov	A,252
		ret
		mov	253,R1
		mov	A,253
		ret
		mov	254,R1
		mov	A,254
		ret
		mov	255,R1
		mov	A,255
		ret

;----------------------------------------------------------------------------


;============================================================================
;  RELOGIO (RTC DS1307 / DS3231, endereco I2C 68h) e LCD (PCF8574)
;============================================================================
lcdadr		equ	19H			;endereco I2C (8 bits, ja deslocado) do backpack
lcdrow		equ	1AH			;linha atual do cursor
lcdcol		equ	1BH			;coluna atual do cursor
lcdcols		equ	1CH			;colunas do LCD (16 ou 20)
lcdrows		equ	1DH			;linhas do LCD (2 ou 4)
lcdem		equ	1EH			;mascara do sinal E em uso: 04h (E) ou 02h (E2, 2o controlador do 40x4)
lcdtyp		equ	1FH			;1 = LCD 40x4 (dois controladores; E2 ligado ao bit RW do PCF8574)

;----- nucleo I2C (usado pelos comandos novos) ------------------------------
i_start:	setb	SDA			;START: SDA cai com SCL alto
		setb	SCL
		lcall	delay
		clr	SDA
		lcall	delay
		clr	SCL
		ret
i_stop:		clr	SDA			;STOP: SDA sobe com SCL alto
		setb	SCL
		lcall	delay
		setb	SDA
		lcall	delay
		ret
i_wr:		mov	R6,#8			;envia A; volta C=1 se NAK
iw1:		rlc	A
		mov	SDA,C
		setb	SCL
		lcall	delay
		clr	SCL
		djnz	R6,iw1
		setb	SDA
		setb	SCL
		lcall	delay
		mov	C,SDA
		clr	SCL
		ret
i_rd:		mov	R6,#8			;le um byte em A; R5=1: NAK (ultimo), 0: ACK
		setb	SDA
ir1:		setb	SCL
		lcall	delay
		mov	C,SDA
		rlc	A
		clr	SCL
		djnz	R6,ir1
		push	ACC
		mov	A,R5
		rrc	A
		mov	SDA,C
		setb	SCL
		lcall	delay
		clr	SCL
		setb	SDA
		pop	ACC
		ret

;----- RTCR (registrador) variavel  -  le o registrador do relogio ----------
;      Registradores 0-6 (segundos, minutos, hora, dia da semana, dia, mes,
;      ano) voltam como numero normal (BCD ja convertido).
rtcr:		sjmp	rtcr0
rtcr_e:		ljmp	rtcerror
rtcr_n:		ljmp	rtcnack
rtcr0:		mov	A,#39H			;argumento entre parenteses
		lcall	0C030H
		mov	A,#1
		lcall	0C030H
		cjne	R3,#0,rtcr_e
		mov	A,R1
		clr	C
		subb	A,#40H
		jnc	rtcr_e
		lcall	i_start
		mov	A,#0D0H			;68h escrita
		lcall	i_wr
		jc	rtcr_n
		mov	A,R1
		mov	temp1,R1
		lcall	i_wr
		jc	rtcr_n
		lcall	i_start
		mov	A,#0D1H			;68h leitura
		lcall	i_wr
		jc	rtcr_n
		mov	R5,#1
		lcall	i_rd
		mov	R4,A
		lcall	i_stop
		mov	A,temp1
		clr	C
		subb	A,#7
		mov	A,R4
		jnc	rtcr1			;registradores >= 7: valor cru
		mov	R4,A			;BCD -> binario
		swap	A
		anl	A,#0FH
		mov	B,#10
		mul	AB
		mov	B,A
		mov	A,R4
		anl	A,#0FH
		add	A,B
rtcr1:		mov	R0,A
		mov	R2,#0
		mov	A,#9AH
		lcall	0C030H
		mov	A,#43H
		ljmp	0C030H

;----- RTCW (registrador) valor  -  grava no relogio ------------------------
;      Para registradores 0-6 o valor e dado em decimal normal (ex.: RTCW (2) 14).
rtcw:		sjmp	rtcw0
rtcw_e:		ljmp	rtcerror
rtcw_n:		ljmp	rtcnack
rtcw0:		mov	A,#39H
		lcall	0C030H
		mov	A,#1
		lcall	0C030H
		cjne	R3,#0,rtcw_e
		mov	A,R1
		clr	C
		subb	A,#40H
		jnc	rtcw_e
		mov	temp1,R1
		mov	A,#39H
		lcall	0C030H
		mov	A,#1
		lcall	0C030H
		cjne	R3,#0,rtcw_e
		mov	A,temp1
		clr	C
		subb	A,#7
		mov	A,R1
		jnc	rtcw1			;registradores >= 7: valor cru
		mov	B,#10			;binario -> BCD
		div	AB
		swap	A
		orl	A,B
rtcw1:		mov	R4,A
		lcall	i_start
		mov	A,#0D0H
		lcall	i_wr
		jc	rtcw_n
		mov	A,temp1
		lcall	i_wr
		jc	rtcw_n
		mov	A,R4
		lcall	i_wr
		jc	rtcw_n
		lcall	i_stop
		ret

rtcnack:	lcall	i_stop
rtcerror:	mov	A,#7
		lcall	0C030H
		mov	R3,#high rtcerrmsg
		mov	R1,#low rtcerrmsg
		ljmp	error
rtcerrmsg:	db	'ERROR: RTC NOT FOUND OR BAD ARGUMENT'
		db	22H

;----- LCD HD44780 em 4 bits via PCF8574 (P0=RS P1=RW P2=E P3=luz P4-7=D4-D7)
lcd_pcf:	mov	R2,A			;envia o byte A ao PCF8574
		lcall	i_start
		mov	A,lcdadr
		lcall	i_wr
		mov	A,R2
		lcall	i_wr
		lcall	i_stop
		mov	A,R2			;devolve A intacto
		ret
lcd_nib:	orl	A,#08H			;luz ligada
		orl	A,R4			;RS
		lcall	lcd_pcf			;E=0
		orl	A,lcdem			;E=1  (E ou E2)
		lcall	lcd_pcf
		anl	A,#0F9H			;E=0 (limpa E e E2; A foi preservado pelo R2)
		ljmp	lcd_pcf
lcd_send:	mov	R3,A			;A = byte, R4 = RS (0 comando, 1 dado)
		anl	A,#0F0H
		lcall	lcd_nib
		mov	A,R3
		swap	A
		anl	A,#0F0H
		lcall	lcd_nib
lcd_wait:	mov	R7,#4			;~2 ms (suficiente ate para CLS)
lw1:		mov	R6,#0
lw2:		djnz	R6,lw2
		djnz	R7,lw1
		ret
lcd_cmd:	mov	R4,#0
		ljmp	lcd_send
lcd_dat:	mov	R4,#1
		ljmp	lcd_send

;----- LCDINIT (endereco) colunas  -  inicia o LCD e liga PRINT ao LCD via UO 1
;      Ex.: LCDINIT (0X27) 1602    (endereco 27h ou 3Fh; tipo 1602, 2002, 2004 ou 4002)
;      (a forma antiga LCDINIT (0X27) 16 continua valendo: 16 ou 20 colunas)
lcdinit:		sjmp	lcdinit0
lcdi_e:		ljmp	lcderr
lcdinit0:		mov	A,#39H
		lcall	0C030H
		mov	A,#1
		lcall	0C030H
		cjne	R3,#0,lcdi_e
		mov	A,R1
		jz	lcdi_e
		jb	Acc.7,lcdi_e
		clr	C
		rlc	A			;endereco de 7 para 8 bits
		mov	lcdadr,A
		mov	A,#39H
		lcall	0C030H
		mov	A,#1
		lcall	0C030H
		mov	lcdcols,R1
		mov	lcdrows,#2
		mov	lcdtyp,#0
		mov	lcdem,#04H
		mov	A,R3
		jz	li00			;forma antiga: so o numero de colunas
		mov	A,R3			;tipo = colunas*100+linhas: 1602 2002 2004 4002
		cjne	A,#06H,lt2
		mov	A,R1
		cjne	A,#42H,lcdi_f		;1602 = 0642h
		mov	lcdcols,#16
		sjmp	li0
lt2:		cjne	A,#07H,lt3
		mov	A,R1
		mov	lcdcols,#20
		cjne	A,#0D2H,lt2b		;2002 = 07D2h
		sjmp	li0
lt2b:		cjne	A,#0D4H,lcdi_f		;2004 = 07D4h
		mov	lcdrows,#4
		sjmp	li0
lt3:		cjne	A,#0FH,lcdi_f
		mov	A,R1
		mov	lcdcols,#40
		cjne	A,#0A2H,lt4		;4002 = 0FA2h
		sjmp	li0
lt4:		cjne	A,#0A4H,lcdi_f		;4004 = 0FA4h: dois controladores
		mov	lcdrows,#4
		mov	lcdtyp,#1
		sjmp	li0
lcdi_f:		ljmp	lcderr
li00:		cjne	R1,#20,li0
		mov	lcdrows,#4
li0:		mov	R5,#25			;espera >40 ms apos ligar
li1:		lcall	lcd_wait
		djnz	R5,li1
		lcall	lcd_hwinit		;inicia o controlador 1 (E)
		mov	A,lcdtyp
		jz	li9
		mov	lcdem,#02H		;40x4: inicia tambem o controlador 2 (E2)
		lcall	lcd_hwinit
		mov	lcdem,#04H
li9:
		lcall	lcdclr
		mov	dptr,#7F30H		;instala LJMP lcdout em 7F30H (UO 1)
		mov	A,#02H
		movx	@dptr,A
		inc	dptr
		mov	A,#high lcdout
		movx	@dptr,A
		inc	dptr
		mov	A,#low lcdout
		movx	@dptr,A
		ret
lcderr:		mov	A,#7
		lcall	0C030H
		mov	R3,#high lcderrmsg
		mov	R1,#low lcderrmsg
		ljmp	error
lcderrmsg:	db	'ERROR: BAD LCD ARGUMENT'
		db	22H

lcd_hwinit:
		mov	R4,#0
		mov	R5,#3
li2:		mov	A,#30H			;modo 8 bits, tres vezes
		lcall	lcd_nib
		lcall	lcd_wait
		lcall	lcd_wait
		djnz	R5,li2
		mov	A,#20H			;passa para 4 bits
		lcall	lcd_nib
		lcall	lcd_wait
		mov	A,#28H			;4 bits, 2 linhas, 5x8
		lcall	lcd_cmd
		mov	A,#0CH			;display ligado, sem cursor
		lcall	lcd_cmd
		mov	A,#06H			;cursor anda para a direita
		lcall	lcd_cmd
		ret

lcdclr:		mov	A,lcdtyp
		jz	lcl1
		mov	lcdem,#02H		;40x4: limpa o 2o controlador tambem
		mov	A,#01H
		lcall	lcd_cmd
		mov	lcdem,#04H
lcl1:		mov	A,#01H
		lcall	lcd_cmd
		mov	lcdrow,#0
		mov	lcdcol,#0
		ret
lcdcls:		ljmp	lcdclr

;----- posiciona o cursor: R1 = linha (0..3), R2 = coluna ----------------------
lcd_goto2:	mov	A,R1
		mov	lcdrow,A
		mov	lcdcol,R2
		mov	A,lcdtyp
		jz	lg1
		mov	lcdem,#04H		;40x4: linhas 0-1 no controlador 1, 2-3 no controlador 2
		mov	A,R1
		jnb	Acc.1,lg0
		mov	lcdem,#02H
lg0:		anl	A,#1
		sjmp	lg2
lg1:		mov	A,R1
lg2:		mov	dptr,#rowtab
		movc	A,@A+dptr		;endereco DDRAM do inicio da linha
		add	A,lcdcol
		orl	A,#80H
		ljmp	lcd_cmd
rowtab:		db	00H,40H,14H,54H		;16x2 e 20x4

;----- LCDPOS (linha) coluna  -  linha 0..3, coluna 0..19 --------------------
lcdpos:		sjmp	lpos0
lpos_e:		ljmp	lcderr
lpos0:		mov	A,#39H
		lcall	0C030H
		mov	A,#1
		lcall	0C030H
		cjne	R3,#0,lpos_e
		mov	temp1,R1
		mov	A,#39H
		lcall	0C030H
		mov	A,#1
		lcall	0C030H
		cjne	R3,#0,lpos_e
		mov	A,R1
		mov	R2,A
		mov	R1,temp1
		mov	A,R1
		clr	C
		subb	A,#4
		jnc	lpos_e
		sjmp	lcd_goto2

;----- LCDCHR codigo  -  escreve um caractere (codigo ASCII) ------------------
lcdchr:		sjmp	lcdchr0
lcdc_e:		ljmp	lcderr
lcdchr0:		mov	A,#39H
		lcall	0C030H
		mov	A,#1
		lcall	0C030H
		cjne	R3,#0,lcdc_e
		mov	A,R1
		ljmp	lcdout

;----- lcdout: chamado pelo BASIC (UO 1) para cada caractere do PRINT ---------
;      CR volta ao inicio da proxima linha; LF e ignorado; FF limpa a tela.
lcdout:		push	PSW			;preserva tudo que o BASIC possa estar usando
		push	B
		push	DPL
		push	DPH
		push	00H
		push	01H
		push	02H
		push	03H
		push	04H
		push	05H
		push	06H
		push	07H
		lcall	lcdout0
		pop	07H
		pop	06H
		pop	05H
		pop	04H
		pop	03H
		pop	02H
		pop	01H
		pop	00H
		pop	DPH
		pop	DPL
		pop	B
		pop	PSW
		ret
lcdout0:		cjne	A,#0AH,lo1
		ret
lo1:		cjne	A,#0DH,lo2
		mov	A,lcdrow
		inc	A
		cjne	A,lcdrows,lo1b
		clr	A
lo1b:		mov	R1,A
		mov	R2,#0
		ljmp	lcd_goto2
lo2:		cjne	A,#0CH,lo3
		ljmp	lcdclr
lo3:		push	ACC
		mov	A,lcdcol
		cjne	A,lcdcols,lo3a		;chegou ao fim da linha: vai para a proxima
lo3a:		jc	lo4
		mov	A,lcdrow
		inc	A
		cjne	A,lcdrows,lo3b
		clr	A
lo3b:		mov	R1,A
		mov	R2,#0
		lcall	lcd_goto2
lo4:		pop	ACC
		inc	lcdcol
		ljmp	lcd_dat


;----- BEEP freq, ms  -  tom de freq Hz durante ms milissegundos no pino P3.5 --
;      (T1, no CN1). freq: 40 a 10239 Hz. ms: 0 a 65535 (0 nao faz nada).
;      Onda quadrada por software: o tom e a duracao tem erro de uns 5 %.
;      Ao terminar o pino fica em nivel BAIXO (nao deixa corrente no buzzer).
BUZZ		bit	0B5H			;P3.5
beep:		sjmp	beep0
beep_e:		ljmp	beeperr
beep0:		mov	A,#39H			;freq
		lcall	0C030H
		mov	A,#1			;-> R3:R1
		lcall	0C030H
		mov	DPTR,#7D04H		;guarda freq em 7D04h
		mov	A,R1
		movx	@DPTR,A
		inc	DPTR
		mov	A,R3
		movx	@DPTR,A
		lcall	skipcomma		;pula espacos e a virgula entre os argumentos
		mov	A,#39H			;ms
		lcall	0C030H
		mov	A,#1
		lcall	0C030H
		mov	temp1,R1
		mov	status,R3
		mov	DPTR,#7D04H		;recupera freq em R3:R1
		movx	A,@DPTR
		mov	R1,A
		inc	DPTR
		movx	A,@DPTR
		mov	R3,A
		mov	A,temp1
		orl	A,status
		jnz	beep2
		ret				;ms = 0: nada a fazer
beep2:
		mov	A,R3
		clr	C
		subb	A,#28H
		jnc	beep_e			;freq >= 10240
		mov	A,R3
		jnz	beep1
		mov	A,R1
		clr	C
		subb	A,#40
		jc	beep_e			;freq < 40
beep1:		mov	R2,#03H			;N = 222650 / freq - 18 (por subtracoes; constantes calibradas)
		mov	R4,#65H
		mov	R5,#0BAH
		mov	R6,#00H
		mov	R7,#00H
bdiv:		mov	A,R5
		clr	C
		subb	A,R1
		mov	R5,A
		mov	A,R4
		subb	A,R3
		mov	R4,A
		mov	A,R2
		subb	A,#00H
		mov	R2,A
		jc	bdone
		inc	R7
		cjne	R7,#00H,bdiv
		inc	R6
		sjmp	bdiv
bdone:		mov	A,R7			;N - correcao do tempo gasto pelo laco
		clr	C
		subb	A,#18
		mov	R7,A
		mov	A,R6
		subb	A,#00H
		mov	R6,A
		jnc	bn_ok			;se ficou negativo, N = 1
		mov	R6,#00H
		mov	R7,#01H
bn_ok:		mov	DPTR,#7D00H		;guarda N em 7D00h (RAM reservada)
		mov	A,R7
		movx	@DPTR,A
		inc	DPTR
		mov	A,R6
		movx	@DPTR,A
		mov	A,R1			;R3:R1 = 2 x freq
		add	A,R1
		mov	R1,A
		mov	A,R3
		addc	A,R3
		mov	R3,A
		mov	R6,#00H			;acumulador (R6:R7)
		mov	R7,#00H
bms:		mov	A,R7			;acc = acc + 2f ; c = acc / 1000
		add	A,R1
		mov	R7,A
		mov	A,R6
		addc	A,R3
		mov	R6,A
		mov	R0,#00H
bc1:		mov	A,R7
		clr	C
		subb	A,#0E8H
		mov	R2,A
		mov	A,R6
		subb	A,#03H
		jc	bc2
		mov	R6,A
		mov	A,R2
		mov	R7,A
		inc	R0
		sjmp	bc1
bc2:		mov	A,R0
		jz	bnext
		cpl	BUZZ			;meio periodo
		mov	DPTR,#7D00H
		movx	A,@DPTR
		mov	R4,A
		inc	DPTR
		movx	A,@DPTR
		mov	R5,A
		mov	A,R4
		jz	bd0
		inc	R5
bd0:		djnz	R4,bd0
		djnz	R5,bd0
		dec	R0
		sjmp	bc2
bnext:		mov	A,temp1			;ms = ms - 1
		clr	C
		subb	A,#1
		mov	temp1,A
		mov	A,status
		subb	A,#0
		mov	status,A
		orl	A,temp1
		jnz	bms
beep_x:		clr	BUZZ
		ret

;----- skipcomma: avanca o ponteiro de texto do BASIC sobre espacos e UMA virgula
;      (o servico 39H do BASIC nao aceita virgula; o ponteiro fica em 08h/0Ah)
skipcomma:	mov	DPL,08H
		mov	DPH,0AH
		movx	A,@DPTR
		cjne	A,#' ',skc1
		inc	08H
		mov	A,08H
		jnz	skipcomma
		inc	0AH
		sjmp	skipcomma
skc1:		cjne	A,#',',skc9
		inc	08H
		mov	A,08H
		jnz	skc9
		inc	0AH
skc9:		ret

beeperr:	mov	A,#7
		lcall	0C030H
		mov	R3,#high beepmsg
		mov	R1,#low beepmsg
		ljmp	error
beepmsg:	db	'ERROR: BEEP FREQ 40-10239, MS 0-65535'
		db	22H


; ===================== SD/FAT - nucleo =====================
SCK	BIT	92H
MOSI	BIT	93H
MISO	BIT	94H
CS	BIT	0B3H
BUF	EQU	7D00H
LBA	EQU	7F40H
SDHC	EQU	7F44H
CNT	EQU	7F45H
FTYPE	EQU	7F46H
SPC	EQU	7F47H
NFATS	EQU	7F48H
DIRIDX	EQU	7F49H
CURSC	EQU	7F4AH
MNTOK	EQU	7F4BH
FATLBA	EQU	7F4CH
FATSZ	EQU	7F50H
ROOTLBA	EQU	7F54H
DATALBA	EQU	7F58H
ROOTCL	EQU	7F5CH
CURCL	EQU	7F60H
CURLBA	EQU	7F64H
DLEFT	EQU	7F68H
RSECS	EQU	7F6CH
FCLUS	EQU	7F70H
FSIZE	EQU	7F74H
NAME	EQU	7F78H
FOFF	EQU	7F83H
PART	EQU	7F84H
CARG	EQU	7F88H
DIRSEC	EQU	7F8CH
DIRFI	EQU	7F90H
DEST	EQU	7F91H
FREECL	EQU	7F93H
LASTCL	EQU	7F97H
T1	EQU	7F9BH
T2	EQU	7F9FH

; ---------- 32 bits: big-endian em XRAM, R4..R7 (R4=MSB) ----------
ld32:	MOVX	A,@DPTR
	MOV	R4,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	R5,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	R6,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	R7,A
	RET
st32:	MOV	A,R4
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R5
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R6
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R7
	MOVX	@DPTR,A
	RET
; le 4 bytes little-endian de (DPTR) para R4..R7
ldle32:	MOVX	A,@DPTR
	MOV	R7,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	R6,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	R5,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	R4,A
	RET
ldle16:	MOVX	A,@DPTR
	MOV	R7,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	R6,A
	MOV	R5,#0
	MOV	R4,#0
	RET
; R4..R7 += (DPTR)
add32m:	INC	DPTR
	INC	DPTR
	INC	DPTR
	MOVX	A,@DPTR
	ADD	A,R7
	MOV	R7,A
	DEC	DPL
	MOVX	A,@DPTR
	ADDC	A,R6
	MOV	R6,A
	DEC	DPL
	MOVX	A,@DPTR
	ADDC	A,R5
	MOV	R5,A
	DEC	DPL
	MOVX	A,@DPTR
	ADDC	A,R4
	MOV	R4,A
	RET
; R4..R7 -= (DPTR); C=1 se houve emprestimo
sub32m:	INC	DPTR
	INC	DPTR
	INC	DPTR
	MOVX	A,@DPTR
	MOV	R3,A
	CLR	C
	MOV	A,R7
	SUBB	A,R3
	MOV	R7,A
	DEC	DPL
	MOVX	A,@DPTR
	MOV	R3,A
	MOV	A,R6
	SUBB	A,R3
	MOV	R6,A
	DEC	DPL
	MOVX	A,@DPTR
	MOV	R3,A
	MOV	A,R5
	SUBB	A,R3
	MOV	R5,A
	DEC	DPL
	MOVX	A,@DPTR
	MOV	R3,A
	MOV	A,R4
	SUBB	A,R3
	MOV	R4,A
	RET
shr32:	CLR	C
	MOV	A,R4
	RRC	A
	MOV	R4,A
	MOV	A,R5
	RRC	A
	MOV	R5,A
	MOV	A,R6
	RRC	A
	MOV	R6,A
	MOV	A,R7
	RRC	A
	MOV	R7,A
	RET
inc32:	INC	R7
	MOV	A,R7
	JNZ	i32x
	INC	R6
	MOV	A,R6
	JNZ	i32x
	INC	R5
	MOV	A,R5
	JNZ	i32x
	INC	R4
i32x:	RET
dec32:	CLR	C
	MOV	A,R7
	SUBB	A,#1
	MOV	R7,A
	MOV	A,R6
	SUBB	A,#0
	MOV	R6,A
	MOV	A,R5
	SUBB	A,#0
	MOV	R5,A
	MOV	A,R4
	SUBB	A,#0
	MOV	R4,A
	RET
shl32:	CLR	C
	MOV	A,R7
	RLC	A
	MOV	R7,A
	MOV	A,R6
	RLC	A
	MOV	R6,A
	MOV	A,R5
	RLC	A
	MOV	R5,A
	MOV	A,R4
	RLC	A
	MOV	R4,A
	RET
; Z (A=0) se R4..R7 = 0
isz32:	MOV	A,R4
	ORL	A,R5
	ORL	A,R6
	ORL	A,R7
	RET
; LBA := R4..R7
setlba:	MOV	DPTR,#LBA
	LJMP	st32
setbuf:	MOV	DPTR,#DEST
	MOV	A,#HIGH BUF
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,#LOW BUF
	MOVX	@DPTR,A
	RET

; ---------- SPI ----------
spibyte: MOV	R6,#8
sb1:	RLC	A
	MOV	MOSI,C
	SETB	SCK
	MOV	C,MISO
	XCH	A,R5
	RLC	A
	XCH	A,R5
	CLR	SCK
	DJNZ	R6,sb1
	MOV	A,R5
	RET

; R4=cmd, CARG=arg, R3=crc -> R7=R1
sdcmd:	MOV	A,#0FFH
	LCALL	spibyte
	MOV	A,R4
	ORL	A,#40H
	LCALL	spibyte
	MOV	DPTR,#CARG
	MOVX	A,@DPTR
	LCALL	spibyte
	INC	DPTR
	MOVX	A,@DPTR
	LCALL	spibyte
	INC	DPTR
	MOVX	A,@DPTR
	LCALL	spibyte
	INC	DPTR
	MOVX	A,@DPTR
	LCALL	spibyte
	MOV	A,R3
	LCALL	spibyte
	MOV	R2,#16
sc1:	MOV	A,#0FFH
	LCALL	spibyte
	JNB	ACC.7,sc2
	DJNZ	R2,sc1
sc2:	MOV	R7,A
	RET
; CARG := R0..R3 (R0=MSB)
setarg:	MOV	DPTR,#CARG
	MOV	A,R0
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R1
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R2
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R3
	MOVX	@DPTR,A
	RET

; R7=0 ok 1 sem cartao 2 CMD8 3 timeout ACMD41
sdinit:	SETB	CS
	CLR	SCK
	SETB	MOSI
	SETB	MISO
	MOV	R2,#10
si1:	MOV	A,#0FFH
	LCALL	spibyte
	DJNZ	R2,si1
	CLR	CS
	MOV	R0,#0
	MOV	R1,#0
	MOV	R2,#0
	MOV	R3,#0
	LCALL	setarg
	MOV	R4,#0
	MOV	R3,#95H
	LCALL	sdcmd
	MOV	A,R7
	XRL	A,#1
	JZ	si0
	MOV	R7,#1
	LJMP	sierr
si0:	MOV	R0,#0
	MOV	R1,#0
	MOV	R2,#1
	MOV	R3,#0AAH
	LCALL	setarg
	MOV	R4,#8
	MOV	R3,#87H
	LCALL	sdcmd
	MOV	A,R7
	XRL	A,#1
	JZ	si0b
	MOV	R7,#2
	LJMP	sierr
si0b:	MOV	R2,#4
si2:	MOV	A,#0FFH
	LCALL	spibyte
	DJNZ	R2,si2
	MOV	DPTR,#CNT
	CLR	A
	MOVX	@DPTR,A
si3:	MOV	R0,#0
	MOV	R1,#0
	MOV	R2,#0
	MOV	R3,#0
	LCALL	setarg
	MOV	R4,#55
	MOV	R3,#65H
	LCALL	sdcmd
	MOV	R0,#40H
	MOV	R1,#0
	MOV	R2,#0
	MOV	R3,#0
	LCALL	setarg
	MOV	R4,#41
	MOV	R3,#77H
	LCALL	sdcmd
	MOV	A,R7
	JZ	si4
	MOV	DPTR,#CNT
	MOVX	A,@DPTR
	INC	A
	MOVX	@DPTR,A
	JNZ	si3
	MOV	R7,#3
	LJMP	sierr
si4:	MOV	R0,#0
	MOV	R1,#0
	MOV	R2,#0
	MOV	R3,#0
	LCALL	setarg
	MOV	R4,#58
	MOV	R3,#0FDH
	LCALL	sdcmd
	MOV	A,#0FFH
	LCALL	spibyte
	ANL	A,#40H
	MOV	DPTR,#SDHC
	MOVX	@DPTR,A
	MOV	R2,#3
si5:	MOV	A,#0FFH
	LCALL	spibyte
	DJNZ	R2,si5
	SETB	CS
	MOV	A,#0FFH
	LCALL	spibyte
	MOV	R7,#0
	RET
sierr:	SETB	CS
	RET

; LBA -> CARG (SDSC: x512)
lba2arg: MOV	DPTR,#LBA
	LCALL	ld32
	MOV	DPTR,#SDHC
	MOVX	A,@DPTR
	JNZ	la1
	MOV	A,R5
	MOV	R4,A
	MOV	A,R6
	MOV	R5,A
	MOV	A,R7
	MOV	R6,A
	MOV	R7,#0
	LCALL	shl32
la1:	MOV	DPTR,#CARG
	LJMP	st32

; le setor LBA para (DEST). R7=0 ok
rdsec:	LCALL	lba2arg
	CLR	CS
	MOV	R4,#17
	MOV	R3,#0FFH
	LCALL	sdcmd
	MOV	A,R7
	JNZ	rd9
	MOV	R2,#0
	MOV	R3,#0
rd1:	MOV	A,#0FFH
	LCALL	spibyte
	CJNE	A,#0FEH,rd2
	SJMP	rd3
rd2:	DJNZ	R2,rd1
	DJNZ	R3,rd1
	MOV	R7,#2
	SETB	CS
	RET
rd3:	MOV	DPTR,#DEST
	MOVX	A,@DPTR
	MOV	R0,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	DPL,A
	MOV	DPH,R0
	MOV	R2,#0
	MOV	R3,#2
rd4:	MOV	A,#0FFH
	LCALL	spibyte
	MOVX	@DPTR,A
	INC	DPTR
	DJNZ	R2,rd4
	DJNZ	R3,rd4
	MOV	A,#0FFH
	LCALL	spibyte
	MOV	A,#0FFH
	LCALL	spibyte
	SETB	CS
	MOV	A,#0FFH
	LCALL	spibyte
	MOV	R7,#0
	RET
rd9:	SETB	CS
	MOV	R7,#1
	RET

; grava setor LBA a partir de (DEST). R7=0 ok
wrsec:	LCALL	lba2arg
	CLR	CS
	MOV	R4,#24
	MOV	R3,#0FFH
	LCALL	sdcmd
	MOV	A,R7
	JNZ	wr9
	MOV	A,#0FFH
	LCALL	spibyte
	MOV	A,#0FEH
	LCALL	spibyte
	MOV	DPTR,#DEST
	MOVX	A,@DPTR
	MOV	R0,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	DPL,A
	MOV	DPH,R0
	MOV	R2,#0
	MOV	R3,#2
wr1:	MOVX	A,@DPTR
	LCALL	spibyte
	INC	DPTR
	DJNZ	R2,wr1
	DJNZ	R3,wr1
	MOV	A,#0FFH
	LCALL	spibyte
	MOV	A,#0FFH
	LCALL	spibyte
	MOV	A,#0FFH
	LCALL	spibyte
	ANL	A,#1FH
	CJNE	A,#5,wr8
	MOV	R2,#0
	MOV	R3,#0
wr2:	MOV	A,#0FFH
	LCALL	spibyte
	CJNE	A,#0FFH,wr3
	SJMP	wr7
wr3:	DJNZ	R2,wr2
	DJNZ	R3,wr2
wr8:	SETB	CS
	MOV	R7,#2
	RET
wr7:	SETB	CS
	MOV	A,#0FFH
	LCALL	spibyte
	MOV	R7,#0
	RET
wr9:	SETB	CS
	MOV	R7,#1
	RET

; ===================== FAT =====================
; monta o volume. R7=0 ok; 1 erro SD; 2 sem FAT valida/FAT12
mount:	LCALL	setbuf
	CLR	A
	MOV	DPTR,#LBA
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	MOV	DPTR,#PART
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	LCALL	rdsec
	MOV	A,R7
	JZ	mn1
	MOV	R7,#1
	RET
mn1:	MOV	DPTR,#BUF+0BH
	MOVX	A,@DPTR
	JNZ	mn2
	INC	DPTR
	MOVX	A,@DPTR
	CJNE	A,#2,mn2
	SJMP	mn3
mn2:	MOV	DPTR,#BUF+1C2H		; tipo da 1a particao
	MOVX	A,@DPTR
	JNZ	mn2a
	LJMP	mnbad
mn2a:	MOV	DPTR,#BUF+1C6H
	LCALL	ldle32
	MOV	DPTR,#PART
	LCALL	st32
	LCALL	setlba
	LCALL	rdsec
	MOV	A,R7
	JZ	mn2b
	MOV	R7,#1
	RET
mn2b:	MOV	DPTR,#BUF+0BH
	MOVX	A,@DPTR
	JNZ	mnbad
	INC	DPTR
	MOVX	A,@DPTR
	CJNE	A,#2,mnbad
mn3:	MOV	DPTR,#BUF+0DH		; setores por cluster
	MOVX	A,@DPTR
	JZ	mnbad
	MOV	DPTR,#SPC
	MOVX	@DPTR,A
	MOV	DPTR,#BUF+10H
	MOVX	A,@DPTR
	JZ	mnbad
	MOV	DPTR,#NFATS
	MOVX	@DPTR,A
	MOV	DPTR,#BUF+0EH		; FATLBA = PART + reservados
	LCALL	ldle16
	MOV	DPTR,#PART
	LCALL	add32m
	MOV	DPTR,#FATLBA
	LCALL	st32
	MOV	DPTR,#BUF+16H		; FATSZ16
	LCALL	ldle16
	LCALL	isz32
	JZ	mn32
	MOV	DPTR,#FATSZ
	LCALL	st32
	MOV	DPTR,#BUF+39H		; "FAT12 "?
	MOVX	A,@DPTR
	CJNE	A,#'1',mn16
	INC	DPTR
	MOVX	A,@DPTR
	CJNE	A,#'2',mn16
mnbad:	MOV	R7,#2
	RET
mn16:	MOV	A,#16
	MOV	DPTR,#FTYPE
	MOVX	@DPTR,A
	MOV	DPTR,#BUF+11H		; entradas na raiz /16
	LCALL	ldle16
	MOV	R2,#4
mn16a:	CLR	C
	MOV	A,R6
	RRC	A
	MOV	R6,A
	MOV	A,R7
	RRC	A
	MOV	R7,A
	DJNZ	R2,mn16a
	MOV	DPTR,#RSECS
	LCALL	st32
	LCALL	fatsum			; R4..R7 = FATLBA + nfats*fatsz
	MOV	DPTR,#ROOTLBA
	LCALL	st32
	MOV	DPTR,#RSECS
	LCALL	add32m
	MOV	DPTR,#DATALBA
	LCALL	st32
	LCALL	calcmax
	SJMP	mnok
mn32:	MOV	DPTR,#BUF+24H
	LCALL	ldle32
	MOV	DPTR,#FATSZ
	LCALL	st32
	MOV	A,#32
	MOV	DPTR,#FTYPE
	MOVX	@DPTR,A
	MOV	DPTR,#BUF+2CH
	LCALL	ldle32
	MOV	DPTR,#ROOTCL
	LCALL	st32
	LCALL	fatsum
	MOV	DPTR,#DATALBA
	LCALL	st32
	LCALL	calcmax
mnok:	MOV	A,#1
	MOV	DPTR,#MNTOK
	MOVX	@DPTR,A
	MOV	R7,#0
	RET
; R4..R7 = FATLBA + NFATS*FATSZ
fatsum:	MOV	DPTR,#FATLBA
	LCALL	ld32
	MOV	DPTR,#NFATS
	MOVX	A,@DPTR
	MOV	R2,A
fs1:	MOV	DPTR,#FATSZ
	LCALL	add32m
	DJNZ	R2,fs1
	RET

; CURCL -> R4..R7 = DATALBA + (CURCL-2)*SPC
cl2lba:	MOV	DPTR,#CURCL
	LCALL	ld32
	LCALL	dec32
	LCALL	dec32
	MOV	DPTR,#SPC
	MOVX	A,@DPTR
	MOV	R2,A
cl1:	CJNE	R2,#1,cl2
	SJMP	cl3
cl2:	LCALL	shl32
	MOV	A,R2
	CLR	C
	RRC	A
	MOV	R2,A
	SJMP	cl1
cl3:	MOV	DPTR,#DATALBA
	LJMP	add32m

; SFCL -> FOFF/FOFH (deslocamento no setor) e R4..R7 = LBA do setor na FAT1
SFCL	EQU	7FA7H
FOFH	EQU	7FA3H
fatloc:	MOV	DPTR,#SFCL
	LCALL	ld32
	MOV	DPTR,#FTYPE
	MOVX	A,@DPTR
	CJNE	A,#32,fx16
	MOV	A,R7			; deslocamento = (n & 7F)*4 (9 bits)
	ANL	A,#7FH
	RL	A
	RL	A
	MOV	B,A
	ANL	A,#0FCH
	MOV	DPTR,#FOFF
	MOVX	@DPTR,A
	MOV	A,B
	ANL	A,#3
	MOV	DPTR,#FOFH
	MOVX	@DPTR,A
	MOV	A,R7			; setor = n >> 7
	RLC	A
	MOV	A,R6
	RLC	A
	MOV	R7,A
	MOV	A,R5
	RLC	A
	MOV	R6,A
	MOV	A,R4
	RLC	A
	MOV	R5,A
	MOV	R4,#0
	SJMP	fx2
fx16:	MOV	A,R7			; deslocamento = (n & FF)*2
	CLR	C
	RLC	A
	MOV	DPTR,#FOFF
	MOVX	@DPTR,A
	CLR	A
	RLC	A
	MOV	DPTR,#FOFH
	MOVX	@DPTR,A
	MOV	A,R6
	MOV	R7,A
	MOV	R6,#0
	MOV	R5,#0
	MOV	R4,#0
fx2:	MOV	DPTR,#FATLBA
	LJMP	add32m

; CURCL := proximo cluster da cadeia. R7=0 ok, 1 fim/invalido, 2 erro SD
fatnext: MOV	DPTR,#CURCL
	LCALL	ld32
	MOV	DPTR,#SFCL
	LCALL	st32
	LCALL	fatloc
	LCALL	setlba
	LCALL	setbuf
	LCALL	rdsec
	MOV	A,R7
	JZ	fn3
	MOV	R7,#2
	RET
fn3:	MOV	DPTR,#FOFH
	MOVX	A,@DPTR
	ADD	A,#HIGH BUF
	MOV	R2,A
	MOV	DPTR,#FOFF
	MOVX	A,@DPTR
	MOV	DPL,A
	MOV	DPH,R2
	MOV	R2,DPH
	MOV	R3,DPL
	MOV	DPTR,#FTYPE
	MOVX	A,@DPTR
	MOV	DPH,R2
	MOV	DPL,R3
	CJNE	A,#32,fn4
	LCALL	ldle32
	MOV	A,R4
	ANL	A,#0FH
	MOV	R4,A
	SJMP	fn5
fn4:	LCALL	ldle16
fn5:	LCALL	iseoc
	JC	fnend
	MOV	DPTR,#CURCL
	LCALL	st32
	MOV	R7,#0
	RET
fnend:	MOV	R7,#1
	RET
; C=1 se R4..R7 for fim de cadeia ou invalido (<2)
iseoc:	MOV	A,R6
	CJNE	A,#0FFH,ie1
	MOV	A,R7
	CJNE	A,#0F8H,ie0
ie0:	JNC	ie9
ie1:	MOV	A,R4
	ORL	A,R5
	ORL	A,R6
	JNZ	ie8
	MOV	A,R7
	CJNE	A,#2,ie2
ie2:	JC	ie9
ie8:	CLR	C
	RET
ie9:	SETB	C
	RET

; DPTR := endereco da entrada DIRIDX em BUF
direntp: MOV	DPTR,#DIRIDX
	MOVX	A,@DPTR
	MOV	R0,A
	ANL	A,#7
	SWAP	A
	RL	A
	MOV	B,A
	MOV	A,R0
	RR	A
	RR	A
	RR	A
	ANL	A,#1
	ADD	A,#HIGH BUF
	MOV	DPH,A
	MOV	DPL,B
	RET

; inicia varredura da raiz, setor 0 em BUF. R7=0 ok
dirfirst: CLR	A
	MOV	DPTR,#DIRIDX
	MOVX	@DPTR,A
	MOV	DPTR,#CURSC
	MOVX	@DPTR,A
	MOV	DPTR,#FTYPE
	MOVX	A,@DPTR
	CJNE	A,#32,df16
	MOV	DPTR,#ROOTCL
	LCALL	ld32
	MOV	DPTR,#CURCL
	LCALL	st32
	LCALL	cl2lba
	SJMP	dfrd0
df16:	MOV	DPTR,#RSECS
	LCALL	ld32
	MOV	DPTR,#DLEFT
	LCALL	st32
	MOV	DPTR,#ROOTLBA
	LCALL	ld32
dfrd0:	MOV	DPTR,#CURLBA
	LCALL	st32
dfrd:	MOV	DPTR,#CURLBA
	LCALL	ld32
	LCALL	setlba
	LCALL	setbuf
	LCALL	rdsec
	MOV	A,R7
	JZ	dfz
	MOV	R7,#2
dfz:	RET
; proxima entrada. R7=0 ok, 1 fim, 2 erro
dirnext: MOV	DPTR,#DIRIDX
	MOVX	A,@DPTR
	INC	A
	MOVX	@DPTR,A
	CJNE	A,#16,dn1
	SJMP	dn2
dn1:	MOV	R7,#0
	RET
dn2:	CLR	A
	MOVX	@DPTR,A
	MOV	DPTR,#FTYPE
	MOVX	A,@DPTR
	CJNE	A,#32,dn16
	MOV	DPTR,#CURSC
	MOVX	A,@DPTR
	INC	A
	MOVX	@DPTR,A
	MOV	R2,A
	MOV	DPTR,#SPC
	MOVX	A,@DPTR
	XRL	A,R2
	JNZ	dninc
	CLR	A
	MOV	DPTR,#CURSC
	MOVX	@DPTR,A
	LCALL	fatnext
	MOV	A,R7
	JZ	dn3
	RET			; 1 fim, 2 erro
dn3:	LCALL	cl2lba
	MOV	DPTR,#CURLBA
	LCALL	st32
	LJMP	dfrd
dn16:	MOV	DPTR,#DLEFT
	LCALL	ld32
	LCALL	dec32
	MOV	DPTR,#DLEFT
	LCALL	st32
	LCALL	isz32
	JNZ	dninc
	MOV	R7,#1
	RET
dninc:	MOV	DPTR,#CURLBA
	LCALL	ld32
	LCALL	inc32
	MOV	DPTR,#CURLBA
	LCALL	st32
	LJMP	dfrd

; Entrada atual: A=0 fim da raiz; A=1 ignorar; A=2 valida
entkind: LCALL	direntp
	MOVX	A,@DPTR
	JNZ	ek1
	RET			; A=0 fim
ek1:	CJNE	A,#0E5H,ek2
	MOV	A,#1
	RET
ek2:	MOV	A,DPL
	ADD	A,#11
	MOV	DPL,A
	MOVX	A,@DPTR
	ANL	A,#0FH
	CJNE	A,#0FH,ek3
	MOV	A,#1
	RET
ek3:	MOVX	A,@DPTR
	JNB	ACC.3,ek4
	MOV	A,#1
	RET
ek4:	MOV	A,#2
	RET

; procura NAME na raiz. R7=0 achou (FCLUS,FSIZE,DIRSEC,DIRFI), 1 nao achou, 2 erro SD
dirfind: LCALL	dirfirst
	MOV	A,R7
	JZ	df_l
	RET
df_l:	LCALL	entkind
	JZ	df_nf
	CJNE	A,#2,df_nx
	LCALL	cmpname
	JNZ	df_nx
	LCALL	getent
	MOV	R7,#0
	RET
df_nx:	LCALL	dirnext
	MOV	A,R7
	JZ	df_l
	CJNE	A,#1,df_er
df_nf:	MOV	R7,#1
	RET
df_er:	MOV	R7,#2
	RET
; A=0 se a entrada atual tem o nome NAME
cmpname: MOV	R1,#0
cn1:	MOV	DPTR,#NAME
	MOV	A,R1
	ADD	A,DPL
	MOV	DPL,A
	MOVX	A,@DPTR
	MOV	R3,A
	LCALL	direntp
	MOV	A,R1
	ADD	A,DPL
	MOV	DPL,A
	MOVX	A,@DPTR
	CJNE	A,03H,cn9
	INC	R1
	CJNE	R1,#11,cn1
	CLR	A
	RET
cn9:	MOV	A,#1
	RET
; copia dados da entrada atual
getent:	LCALL	direntp
	MOV	A,DPL
	ADD	A,#20
	MOV	DPL,A
	MOVX	A,@DPTR
	MOV	R5,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	R4,A
	MOV	DPTR,#FTYPE
	MOVX	A,@DPTR
	CJNE	A,#32,ge1
	SJMP	ge1b
ge1:	MOV	R4,#0
	MOV	R5,#0
ge1b:	LCALL	direntp
	MOV	A,DPL
	ADD	A,#26
	MOV	DPL,A
	MOVX	A,@DPTR
	MOV	R7,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	R6,A
	MOV	DPTR,#FCLUS
	LCALL	st32
	LCALL	direntp
	MOV	A,DPL
	ADD	A,#28
	MOV	DPL,A
	LCALL	ldle32
	MOV	DPTR,#FSIZE
	LCALL	st32
	MOV	DPTR,#CURLBA
	LCALL	ld32
	MOV	DPTR,#DIRSEC
	LCALL	st32
	MOV	DPTR,#DIRIDX
	MOVX	A,@DPTR
	MOV	DPTR,#DIRFI
	MOVX	@DPTR,A
	RET

MAXCL	EQU	7FAFH
; MAXCL = (setores_totais - (DATALBA-PART)) / SPC + 2  (BPB ainda em BUF)
calcmax:	MOV	DPTR,#BUF+13H
	LCALL	ldle16
	LCALL	isz32
	JNZ	mc1
	MOV	DPTR,#BUF+20H
	LCALL	ldle32
mc1:	MOV	DPTR,#PART
	LCALL	add32m
	MOV	DPTR,#DATALBA
	LCALL	sub32m
	MOV	DPTR,#SPC
	MOVX	A,@DPTR
	MOV	R2,A
mc2:	CJNE	R2,#1,mc3
	SJMP	mc4
mc3:	LCALL	shr32
	MOV	A,R2
	CLR	C
	RRC	A
	MOV	R2,A
	SJMP	mc2
mc4:	LCALL	inc32
	LCALL	inc32
	MOV	DPTR,#MAXCL
	LJMP	st32

; ===================== FILES / LOAD =====================
pcrlf:	MOV	A,#13
	LCALL	pc
	MOV	A,#10
	LJMP	pc
; R4..R7 / 10 -> R4..R7, resto em R3
div10:	MOV	R2,#32
	MOV	R3,#0
dv1:	CLR	C
	MOV	A,R7
	RLC	A
	MOV	R7,A
	MOV	A,R6
	RLC	A
	MOV	R6,A
	MOV	A,R5
	RLC	A
	MOV	R5,A
	MOV	A,R4
	RLC	A
	MOV	R4,A
	MOV	A,R3
	RLC	A
	MOV	R3,A
	CLR	C
	SUBB	A,#10
	JC	dv2
	MOV	R3,A
	INC	R7
dv2:	DJNZ	R2,dv1
	RET
pdec32:	MOV	R0,#0
pd1:	LCALL	div10
	MOV	A,R3
	ADD	A,#'0'
	PUSH	ACC
	INC	R0
	LCALL	isz32
	JNZ	pd1
pd2:	POP	ACC
	LCALL	pc
	DJNZ	R0,pd2
	RET
; imprime o nome 8.3 da entrada atual; R2 = colunas
pname:	MOV	R1,#0
	MOV	R2,#0
pn1:	LCALL	direntp
	MOV	A,R1
	ADD	A,DPL
	MOV	DPL,A
	MOVX	A,@DPTR
	CJNE	A,#' ',pn2
	SJMP	pn3
pn2:	LCALL	pc
	INC	R2
	INC	R1
	CJNE	R1,#8,pn1
pn3:	LCALL	direntp
	MOV	A,DPL
	ADD	A,#8
	MOV	DPL,A
	MOVX	A,@DPTR
	CJNE	A,#' ',pn4
	RET
pn4:	MOV	A,#'.'
	LCALL	pc
	INC	R2
	MOV	R1,#8
pn5:	LCALL	direntp
	MOV	A,R1
	ADD	A,DPL
	MOV	DPL,A
	MOVX	A,@DPTR
	CJNE	A,#' ',pn6
	RET
pn6:	LCALL	pc
	INC	R2
	INC	R1
	CJNE	R1,#11,pn5
	RET

; lista a raiz. R7=0 ok, 2 erro SD
files:	LCALL	dirfirst
	MOV	A,R7
	JZ	fl1
	RET
fl1:	LCALL	entkind
	JNZ	fl2
	MOV	R7,#0
	RET
fl2:	CJNE	A,#2,flnx
	LCALL	pname
fl3:	MOV	A,#' '
	LCALL	pc
	INC	R2
	CJNE	R2,#14,fl3
	LCALL	direntp
	MOV	A,DPL
	ADD	A,#11
	MOV	DPL,A
	MOVX	A,@DPTR
	JNB	ACC.4,fl4
	MOV	A,#'<'
	LCALL	pc
	MOV	A,#'D'
	LCALL	pc
	MOV	A,#'I'
	LCALL	pc
	MOV	A,#'R'
	LCALL	pc
	MOV	A,#'>'
	LCALL	pc
	SJMP	fl5
fl4:	LCALL	direntp
	MOV	A,DPL
	ADD	A,#28
	MOV	DPL,A
	LCALL	ldle32
	LCALL	pdec32
fl5:	LCALL	pcrlf
flnx:	LCALL	dirnext
	MOV	A,R7
	JZ	fl1
	CJNE	A,#1,fle
	MOV	R7,#0
	RET
fle:	MOV	R7,#2
	RET

LDEST	EQU	7FA5H
setdest: MOV	DPTR,#LDEST
	MOV	A,#2
	MOVX	@DPTR,A
	INC	DPTR
	CLR	A
	MOVX	@DPTR,A
	RET

; carrega o arquivo NAME para 0200h. R7: 0 ok, 1 nao achou, 2 erro SD, 3 grande, 4 invalido
loadfile: LCALL	dirfind
	MOV	A,R7
	JZ	lf1
	RET
lfbig:	MOV	R7,#3
	RET
lf1:	MOV	DPTR,#FSIZE
	LCALL	ld32
	LCALL	isz32
	JNZ	lf2
	MOV	R7,#4
	RET
lf2:	MOV	A,R4
	ORL	A,R5
	JNZ	lfbig
	MOV	A,R6
	CJNE	A,#79H,lf3
	MOV	A,R7
	JNZ	lfbig
	SJMP	lfok
lf3:	JNC	lfbig
lfok:	MOV	DPTR,#T1
	LCALL	st32
	MOV	DPTR,#FCLUS
	LCALL	ld32
	MOV	DPTR,#CURCL
	LCALL	st32
	LCALL	setdest
lfcl:	LCALL	cl2lba
	MOV	DPTR,#CURLBA
	LCALL	st32
	CLR	A
	MOV	DPTR,#CURSC
	MOVX	@DPTR,A
lfsec:	MOV	DPTR,#LDEST
	MOVX	A,@DPTR
	MOV	R0,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	DPTR,#DEST+1
	MOVX	@DPTR,A
	MOV	DPTR,#DEST
	MOV	A,R0
	MOVX	@DPTR,A
	MOV	DPTR,#CURLBA
	LCALL	ld32
	LCALL	setlba
	LCALL	rdsec
	MOV	A,R7
	JNZ	lferr
	MOV	DPTR,#LDEST
	MOVX	A,@DPTR
	ADD	A,#2
	MOVX	@DPTR,A
	MOV	DPTR,#T1
	LCALL	ld32
	CLR	C
	MOV	A,R6
	SUBB	A,#2
	MOV	R6,A
	MOV	A,R5
	SUBB	A,#0
	MOV	R5,A
	MOV	A,R4
	SUBB	A,#0
	MOV	R4,A
	JC	lfdone
	LCALL	isz32
	JZ	lfdone
	MOV	DPTR,#T1
	LCALL	st32
	MOV	DPTR,#CURLBA
	LCALL	ld32
	LCALL	inc32
	MOV	DPTR,#CURLBA
	LCALL	st32
	MOV	DPTR,#CURSC
	MOVX	A,@DPTR
	INC	A
	MOVX	@DPTR,A
	MOV	R2,A
	MOV	DPTR,#SPC
	MOVX	A,@DPTR
	XRL	A,R2
	JNZ	lfsec
	LCALL	fatnext
	MOV	A,R7
	JZ	lfcl
	CJNE	A,#1,lferr
	SJMP	lfbad
lferr:	LCALL	lfwipe
	MOV	R7,#2
	RET
lfwipe:	MOV	DPTR,#0200H
	MOV	A,#1
	MOVX	@DPTR,A
	RET
lfdone:	LCALL	proglen
	MOV	A,R7
	JNZ	lfbad
	MOV	DPTR,#PLEN
	LCALL	ld32
	MOV	DPTR,#FSIZE
	LCALL	sub32m
	LCALL	isz32
	JNZ	lfbad
	MOV	R7,#0
	RET
lfbad:	LCALL	lfwipe
	MOV	R7,#4
	RET

; ===================== ESCRITA: SAVE / KILL =====================
SFVAL	EQU	7FABH
OLDCL	EQU	7FB3H
NEWCL	EQU	7FB7H
PREV	EQU	7FBBH
HINT	EQU	7FBFH
OFS	EQU	7FC3H
CC	EQU	7FC5H
FRES	EQU	7FC9H
FCNT	EQU	7FCAH
REMS	EQU	7FCBH
PLEN	EQU	7FCDH
SRCP	EQU	7FD1H
OVER	EQU	7FD3H
; DPTR := BUF + FOFH:FOFF
fatptr:	MOV	DPTR,#FOFH
	MOVX	A,@DPTR
	ADD	A,#HIGH BUF
	MOV	R2,A
	MOV	DPTR,#FOFF
	MOVX	A,@DPTR
	MOV	DPL,A
	MOV	DPH,R2
	RET
; DPTR := BUF + OFS
ofsptr:	MOV	DPTR,#OFS
	MOVX	A,@DPTR
	ADD	A,#HIGH BUF
	MOV	R2,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	DPL,A
	MOV	DPH,R2
	RET

; FAT[SFCL] := SFVAL em todas as copias da FAT. R7=0 ok, 2 erro
fatset:	LCALL	fatloc
	MOV	DPTR,#T2
	LCALL	st32
	LCALL	setlba
	LCALL	setbuf
	LCALL	rdsec
	MOV	A,R7
	JZ	wsa
	MOV	R7,#2
	RET
wsa:	MOV	DPTR,#FTYPE
	MOVX	A,@DPTR
	MOV	B,A
	MOV	DPTR,#SFVAL
	LCALL	ld32
	LCALL	fatptr
	MOV	A,R7
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R6
	MOVX	@DPTR,A
	MOV	A,B
	CJNE	A,#32,wsb
	INC	DPTR
	MOV	A,R5
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	A,@DPTR
	ANL	A,#0F0H
	MOV	R0,A
	MOV	A,R4
	ANL	A,#0FH
	ORL	A,R0
	MOVX	@DPTR,A
wsb:	MOV	DPTR,#NFATS
	MOVX	A,@DPTR
	MOV	DPTR,#FCNT
	MOVX	@DPTR,A
wsc:	MOV	DPTR,#T2
	LCALL	ld32
	LCALL	setlba
	LCALL	setbuf
	LCALL	wrsec
	MOV	A,R7
	JZ	wsd
	MOV	R7,#2
	RET
wsd:	MOV	DPTR,#T2
	LCALL	ld32
	MOV	DPTR,#FATSZ
	LCALL	add32m
	MOV	DPTR,#T2
	LCALL	st32
	MOV	DPTR,#FCNT
	MOVX	A,@DPTR
	DEC	A
	MOVX	@DPTR,A
	JNZ	wsc
	MOV	R7,#0
	RET

; procura cluster livre a partir de HINT. R7=0 achou (CC), 1 cheio, 2 erro
findfree: MOV	DPTR,#HINT
	LCALL	ld32
	MOV	A,R4
	ORL	A,R5
	ORL	A,R6
	JNZ	ff0
	MOV	A,R7
	CJNE	A,#2,ff00
ff00:	JNC	ff0
	MOV	R7,#2
ff0:	MOV	DPTR,#CC
	LCALL	st32
	MOV	DPTR,#SFCL
	LCALL	st32
	LCALL	fatloc
	MOV	DPTR,#T1
	LCALL	st32
	LCALL	setlba
	LCALL	setbuf
	LCALL	rdsec
	MOV	A,R7
	JZ	ff0a
	MOV	R7,#2
	RET
ff0a:	MOV	DPTR,#FOFH
	MOVX	A,@DPTR
	MOV	DPTR,#OFS
	MOVX	@DPTR,A
	MOV	DPTR,#FOFF
	MOVX	A,@DPTR
	MOV	DPTR,#OFS+1
	MOVX	@DPTR,A
ff1:	MOV	DPTR,#CC
	LCALL	ld32
	MOV	DPTR,#MAXCL
	LCALL	sub32m
	JC	ff1a
	MOV	R7,#1
	RET
ff1a:	MOV	DPTR,#FTYPE
	MOVX	A,@DPTR
	MOV	B,A
	LCALL	ofsptr
	MOVX	A,@DPTR
	MOV	R0,A
	INC	DPTR
	MOVX	A,@DPTR
	ORL	A,R0
	MOV	R0,A
	MOV	A,B
	CJNE	A,#32,ff1b
	INC	DPTR
	MOVX	A,@DPTR
	ORL	A,R0
	MOV	R0,A
	INC	DPTR
	MOVX	A,@DPTR
	ANL	A,#0FH
	ORL	A,R0
	MOV	R0,A
ff1b:	MOV	A,R0
	JNZ	ff2
	MOV	R7,#0
	RET
ff2:	MOV	A,#2
	XCH	A,B
	CJNE	A,#32,ff3
	MOV	A,#4
	SJMP	ff4
ff3:	MOV	A,#2
ff4:	MOV	R3,A
	MOV	DPTR,#OFS+1
	MOVX	A,@DPTR
	ADD	A,R3
	MOVX	@DPTR,A
	MOV	DPTR,#OFS
	MOVX	A,@DPTR
	ADDC	A,#0
	MOVX	@DPTR,A
	MOV	DPTR,#CC
	LCALL	ld32
	LCALL	inc32
	MOV	DPTR,#CC
	LCALL	st32
	MOV	DPTR,#OFS
	MOVX	A,@DPTR
	CJNE	A,#2,ff5
	CLR	A
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	MOV	DPTR,#T1
	LCALL	ld32
	LCALL	inc32
	MOV	DPTR,#T1
	LCALL	st32
	LCALL	setlba
	LCALL	setbuf
	LCALL	rdsec
	MOV	A,R7
	JZ	ff5
	MOV	R7,#2
	RET
ff5:	LJMP	ff1

; libera a cadeia que comeca em CURCL. R7=0 ok, 2 erro
freechain: MOV	DPTR,#CURCL
	LCALL	ld32
	MOV	DPTR,#SFCL
	LCALL	st32
	LCALL	fatnext
	MOV	A,R7
	MOV	DPTR,#FRES
	MOVX	@DPTR,A
	CJNE	A,#2,fc1
	RET
fc1:	CLR	A
	MOV	DPTR,#SFVAL
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	LCALL	fatset
	MOV	A,R7
	JZ	fc2
	RET
fc2:	MOV	DPTR,#FRES
	MOVX	A,@DPTR
	JZ	freechain
	MOV	R7,#0
	RET

; PLEN = tamanho do programa BASIC em 0200h incluindo o EOF. R7=0 ok, 3 invalido
proglen: MOV	DPTR,#0200H
pl1:	MOVX	A,@DPTR
	CJNE	A,#1,pl2
	MOV	A,DPL
	ADD	A,#1
	MOV	R7,A
	MOV	A,DPH
	ADDC	A,#0FEH
	MOV	R6,A
	MOV	R5,#0
	MOV	R4,#0
	MOV	DPTR,#PLEN
	LCALL	st32
	MOV	R7,#0
	RET
pl2:	JZ	plbad
	ADD	A,DPL
	MOV	DPL,A
	JNC	pl3
	INC	DPH
pl3:	MOV	A,DPH
	CJNE	A,#7BH,pl4
pl4:	JC	pl1
plbad:	MOV	R7,#3
	RET

; acha entrada livre na raiz (00 ou E5): DIRSEC/DIRFI. R7=0 ok, 6 raiz cheia, 2 erro
dirslot: LCALL	dirfirst
	MOV	A,R7
	JZ	ds1
	RET
ds1:	LCALL	direntp
	MOVX	A,@DPTR
	JZ	dsok
	CJNE	A,#0E5H,dsnx
dsok:	MOV	DPTR,#CURLBA
	LCALL	ld32
	MOV	DPTR,#DIRSEC
	LCALL	st32
	MOV	DPTR,#DIRIDX
	MOVX	A,@DPTR
	MOV	DPTR,#DIRFI
	MOVX	@DPTR,A
	MOV	R7,#0
	RET
dsnx:	LCALL	dirnext
	MOV	A,R7
	JZ	ds1
	CJNE	A,#1,dse
	MOV	R7,#6
	RET
dse:	MOV	R7,#2
	RET

; le DIRSEC em BUF e posiciona DIRIDX=DIRFI. R7=0 ok
getdirsec: MOV	DPTR,#DIRSEC
	LCALL	ld32
	LCALL	setlba
	LCALL	setbuf
	LCALL	rdsec
	MOV	DPTR,#DIRFI
	MOVX	A,@DPTR
	MOV	DPTR,#DIRIDX
	MOVX	@DPTR,A
	RET
; grava BUF em DIRSEC. R7=0 ok
putdirsec: MOV	DPTR,#DIRSEC
	LCALL	ld32
	LCALL	setlba
	LCALL	setbuf
	LJMP	wrsec

; remove o arquivo NAME. R7=0 ok, 1 nao achou, 2 erro
killfile: LCALL	dirfind
	MOV	A,R7
	JZ	kf1
	RET
kf1:	LCALL	getdirsec
	MOV	A,R7
	JZ	kf2
	MOV	R7,#2
	RET
kf2:	LCALL	direntp
	MOV	A,#0E5H
	MOVX	@DPTR,A
	LCALL	putdirsec
	MOV	A,R7
	JZ	kf3
	MOV	R7,#2
	RET
kf3:	MOV	DPTR,#FCLUS
	LCALL	ld32
	MOV	A,R4
	ORL	A,R5
	ORL	A,R6
	JNZ	kf4
	MOV	A,R7
	CJNE	A,#2,kf3a
kf3a:	JC	kf5
kf4:	MOV	DPTR,#CURCL
	LCALL	st32
	LCALL	freechain
	RET
kf5:	MOV	R7,#0
	RET

; grava o programa BASIC (0200h..EOF) em NAME. R7: 0 ok, 2 erro SD, 3 programa invalido, 5 disco cheio, 6 raiz cheia
savefile: LCALL	proglen
	MOV	A,R7
	JZ	sv0
	RET
sv0:	LCALL	dirfind
	MOV	A,R7
	JNZ	sv1
	MOV	A,#1
	MOV	DPTR,#OVER
	MOVX	@DPTR,A
	MOV	DPTR,#FCLUS
	LCALL	ld32
	MOV	DPTR,#OLDCL
	LCALL	st32
	SJMP	sv3
sv1:	CJNE	A,#1,sv2
	CLR	A
	MOV	DPTR,#OVER
	MOVX	@DPTR,A
	LCALL	dirslot
	MOV	A,R7
	JZ	sv3
sv2:	RET
sv3:	MOV	DPTR,#PLEN+2		; setores = (PLEN+511)>>9
	MOVX	A,@DPTR
	MOV	R6,A
	INC	DPTR
	MOVX	A,@DPTR
	ADD	A,#0FFH
	MOV	A,R6
	ADDC	A,#1
	CLR	C
	RRC	A
	MOV	DPTR,#REMS
	MOVX	@DPTR,A
	CLR	A
	MOV	DPTR,#PREV
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	MOV	DPTR,#NEWCL
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	MOV	DPTR,#SRCP
	MOV	A,#2
	MOVX	@DPTR,A
	INC	DPTR
	CLR	A
	MOVX	@DPTR,A
	MOV	DPTR,#HINT
	CLR	A
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,#2
	MOVX	@DPTR,A
svcl:	LCALL	findfree
	MOV	A,R7
	JZ	sv4
	CJNE	A,#1,svr
	MOV	R7,#5
svr:	RET
sv4:	MOV	DPTR,#CC		; CURCL := cluster novo
	LCALL	ld32
	MOV	DPTR,#CURCL
	LCALL	st32
	MOV	DPTR,#PREV
	LCALL	ld32
	LCALL	isz32
	JNZ	sv5
	MOV	DPTR,#CC
	LCALL	ld32
	MOV	DPTR,#NEWCL
	LCALL	st32
	SJMP	sv6
sv5:	MOV	DPTR,#PREV
	LCALL	ld32
	MOV	DPTR,#SFCL
	LCALL	st32
	MOV	DPTR,#CC
	LCALL	ld32
	MOV	DPTR,#SFVAL
	LCALL	st32
	LCALL	fatset
	MOV	A,R7
	JZ	sv6
	RET
sv6:	MOV	DPTR,#CC
	LCALL	ld32
	MOV	DPTR,#PREV
	LCALL	st32
	LCALL	inc32
	MOV	DPTR,#HINT
	LCALL	st32
	LCALL	cl2lba
	MOV	DPTR,#CURLBA
	LCALL	st32
	CLR	A
	MOV	DPTR,#CURSC
	MOVX	@DPTR,A
sv7:	MOV	DPTR,#SRCP
	MOVX	A,@DPTR
	MOV	R0,A
	INC	DPTR
	MOVX	A,@DPTR
	MOV	DPTR,#DEST+1
	MOVX	@DPTR,A
	MOV	DPTR,#DEST
	MOV	A,R0
	MOVX	@DPTR,A
	MOV	DPTR,#CURLBA
	LCALL	ld32
	LCALL	setlba
	LCALL	wrsec
	MOV	A,R7
	JZ	sv8
	MOV	R7,#2
	RET
sv8:	MOV	DPTR,#SRCP
	MOVX	A,@DPTR
	ADD	A,#2
	MOVX	@DPTR,A
	MOV	DPTR,#REMS
	MOVX	A,@DPTR
	DEC	A
	MOVX	@DPTR,A
	JZ	sv9
	MOV	DPTR,#CURLBA
	LCALL	ld32
	LCALL	inc32
	MOV	DPTR,#CURLBA
	LCALL	st32
	MOV	DPTR,#CURSC
	MOVX	A,@DPTR
	INC	A
	MOVX	@DPTR,A
	MOV	R2,A
	MOV	DPTR,#SPC
	MOVX	A,@DPTR
	XRL	A,R2
	JNZ	sv7
	LJMP	svcl
sv9:	MOV	DPTR,#PREV		; ultimo cluster := fim de cadeia
	LCALL	ld32
	MOV	DPTR,#SFCL
	LCALL	st32
	MOV	R4,#0FH
	MOV	R5,#0FFH
	MOV	R6,#0FFH
	MOV	R7,#0FFH
	MOV	DPTR,#SFVAL
	LCALL	st32
	LCALL	fatset
	MOV	A,R7
	JZ	sv10
	RET
sv10:	LCALL	getdirsec		; entrada de diretorio
	MOV	A,R7
	JZ	sv11
	MOV	R7,#2
	RET
sv11:	LCALL	direntp
	MOV	R2,#32
sv12:	CLR	A
	MOVX	@DPTR,A
	INC	DPTR
	DJNZ	R2,sv12
	MOV	R1,#0
sv13:	MOV	DPTR,#NAME
	MOV	A,R1
	ADD	A,DPL
	MOV	DPL,A
	MOVX	A,@DPTR
	MOV	R3,A
	LCALL	direntp
	MOV	A,R1
	ADD	A,DPL
	MOV	DPL,A
	MOV	A,R3
	MOVX	@DPTR,A
	INC	R1
	CJNE	R1,#11,sv13
	LCALL	direntp
	MOV	A,DPL
	ADD	A,#11
	MOV	DPL,A
	MOV	A,#20H
	MOVX	@DPTR,A
	LCALL	direntp			; datas (01/01/2023)
	MOV	A,DPL
	ADD	A,#16
	MOV	DPL,A
	MOV	A,#21H
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,#56H
	MOVX	@DPTR,A
	LCALL	direntp
	MOV	A,DPL
	ADD	A,#24
	MOV	DPL,A
	MOV	A,#21H
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,#56H
	MOVX	@DPTR,A
	MOV	DPTR,#NEWCL
	LCALL	ld32
	LCALL	direntp
	MOV	A,DPL
	ADD	A,#26
	MOV	DPL,A
	MOV	A,R7
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R6
	MOVX	@DPTR,A
	LCALL	direntp
	MOV	A,DPL
	ADD	A,#20
	MOV	DPL,A
	MOV	A,R5
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R4
	MOVX	@DPTR,A
	MOV	DPTR,#PLEN
	LCALL	ld32
	LCALL	direntp
	MOV	A,DPL
	ADD	A,#28
	MOV	DPL,A
	MOV	A,R7
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R6
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R5
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,R4
	MOVX	@DPTR,A
	LCALL	putdirsec
	MOV	A,R7
	JZ	sv14
	MOV	R7,#2
	RET
sv14:	MOV	DPTR,#OVER
	MOVX	A,@DPTR
	JNZ	sv15
	MOV	R7,#0
	RET
sv15:	MOV	DPTR,#OLDCL
	LCALL	ld32
	MOV	DPTR,#CURCL
	LCALL	st32
	LJMP	freechain

; ===================== COMANDOS BASIC: SAVE / LOAD / FILES / KILL =====================
TEROT	EQU	0C711H
pc:	MOV	R5,A
	LJMP	TEROT

incptr:	INC	08H
	MOV	A,08H
	JNZ	ip1
	INC	0AH
ip1:	RET

; erro: R7 = codigo 1..9
sderr:	MOV	A,R7
	DEC	A
	RL	A
	MOV	R0,A
	MOV	DPTR,#sdmsgtab
	MOVC	A,@A+DPTR
	MOV	R3,A
	MOV	A,R0
	INC	A
	MOVC	A,@A+DPTR
	MOV	R1,A
	MOV	A,#7
	LCALL	0C030H
	LJMP	error
sdmsgtab: DW	sm1
	DW	sm2
	DW	sm3
	DW	sm4
	DW	sm5
	DW	sm6
	DW	sm7
	DW	sm8
	DW	sm9
sm1:	DB	'ERROR: FILE NOT FOUND'
	DB	22H
sm2:	DB	'ERROR: SD CARD I/O'
	DB	22H
sm3:	DB	'ERROR: BAD OR TOO BIG PROGRAM'
	DB	22H
sm4:	DB	'ERROR: NOT A BASIC FILE'
	DB	22H
sm5:	DB	'ERROR: DISK FULL'
	DB	22H
sm6:	DB	'ERROR: DIRECTORY FULL'
	DB	22H
sm7:	DB	'ERROR: NO SD CARD'
	DB	22H
sm8:	DB	'ERROR: NO FAT16/FAT32 VOLUME'
	DB	22H
sm9:	DB	'ERROR: BAD FILE NAME'
	DB	22H
forb:	DB	'"*+,/:;<=>?[\]|'
	DB	0

; C=1 se o caractere em A for invalido em nome 8.3
okchar:	CJNE	A,#21H,ok1
ok1:	JC	okbad
	CJNE	A,#7FH,ok2
ok2:	JNC	okbad
	MOV	R7,A
	MOV	DPTR,#forb
okl:	CLR	A
	MOVC	A,@A+DPTR
	JZ	okgood
	CJNE	A,07H,okn
okbad:	SETB	C
	RET
okn:	INC	DPTR
	SJMP	okl
okgood:	MOV	A,R7
	CLR	C
	RET

; le "NOME[.EXT]" do texto BASIC para NAME. R7=0 ok, 9 nome ruim
getname: MOV	DPTR,#NAME
	MOV	R2,#11
gn00:	MOV	A,#' '
	MOVX	@DPTR,A
	INC	DPTR
	DJNZ	R2,gn00
gn0:	MOV	DPL,08H
	MOV	DPH,0AH
	MOVX	A,@DPTR
	CJNE	A,#' ',gn1
	LCALL	incptr
	SJMP	gn0
gn1:	CJNE	A,#'"',gnbad
	LCALL	incptr
	MOV	R1,#0
	MOV	R2,#0
	MOV	R3,#0
gn2:	MOV	DPL,08H
	MOV	DPH,0AH
	MOVX	A,@DPTR
	CJNE	A,#'"',gn3
	LCALL	incptr
	SJMP	gnend
gn3:	CJNE	A,#'.',gn4
	MOV	A,R2
	JNZ	gnbad
	MOV	R2,#1
	LCALL	incptr
	SJMP	gn2
gn4:	LCALL	okchar
	JC	gnbad
	CJNE	A,#'a',gn4a
gn4a:	JC	gn4b
	CJNE	A,#7BH,gn4c
gn4c:	JNC	gn4b
	CLR	C
	SUBB	A,#20H
gn4b:	MOV	B,A
	MOV	A,R2
	JNZ	gn5
	CJNE	R1,#8,gn4d
	SJMP	gnbad
gn4d:	MOV	A,R1
	INC	R1
	SJMP	gn6
gn5:	CJNE	R3,#3,gn5a
	SJMP	gnbad
gn5a:	MOV	A,R3
	INC	R3
	ADD	A,#8
gn6:	ADD	A,#LOW NAME
	MOV	DPL,A
	MOV	DPH,#HIGH NAME
	MOV	A,B
	MOVX	@DPTR,A
	LCALL	incptr
	SJMP	gn2
gnend:	MOV	A,R1
	JZ	gnbad
	MOV	A,R3
	JNZ	gnok
	MOV	DPTR,#NAME+8
	MOV	A,#'B'
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,#'A'
	MOVX	@DPTR,A
	INC	DPTR
	MOV	A,#'S'
	MOVX	@DPTR,A
gnok:	MOV	R7,#0
	RET
gnbad:	MOV	R7,#9
	RET

sdopen:	LCALL	sdinit
	MOV	A,R7
	JZ	so1
	MOV	R7,#7
	RET
so1:	LCALL	mount
	MOV	A,R7
	JZ	so9
	CJNE	A,#1,so2
	MOV	R7,#2
	RET
so2:	MOV	R7,#8
so9:	RET

sdsave:	LCALL	getname
	MOV	A,R7
	JNZ	sdfail
	LCALL	sdopen
	MOV	A,R7
	JNZ	sdfail
	LCALL	savefile
	MOV	A,R7
	JNZ	sdfail
	RET
sdload:	LCALL	getname
	MOV	A,R7
	JNZ	sdfail
	LCALL	sdopen
	MOV	A,R7
	JNZ	sdfail
	LCALL	loadfile
	MOV	A,R7
	JNZ	sdfail
	RET
sdkill:	LCALL	getname
	MOV	A,R7
	JNZ	sdfail
	LCALL	sdopen
	MOV	A,R7
	JNZ	sdfail
	LCALL	killfile
	MOV	A,R7
	JNZ	sdfail
	RET
sdfiles: LCALL	sdopen
	MOV	A,R7
	JNZ	sdfail
	LCALL	files
	MOV	A,R7
	JNZ	sdfail
	RET
sdfail:	LJMP	sderr

		end
