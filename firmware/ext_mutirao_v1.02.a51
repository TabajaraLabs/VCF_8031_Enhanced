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

		end
