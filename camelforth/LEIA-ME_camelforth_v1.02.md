# CamelForth 8051 na placa Mutirão - v1.02 (testado no emulador)

Base: CamelForth for the 8051 v1.6 (c) 1994-1999 Bradford J. Rodriguez, na versão de James Bowman (github.com/jamesbowman/8051forth). Licença **GPL v3** (texto em `LICENSE_GPLv3.txt`): quem receber o binário tem direito ao fonte, que está nesta pasta.

## Como usar
1. Carregue o binário no slot 0 da EEPROM pelo monitor: `L 8000` e envie `rom/camelforth_8000_v1.01.bin` por XMODEM-CRC (6487 bytes).
2. Inicie com `B 8000`, ou escolha como slot de partida com `J 0`.
3. Aparece `8051 CamelForth v1.6  18 Aug 1999`. Terminal a 9600 8N1, linhas terminadas em Enter.
4. `BYE` volta ao monitor (faz reset: banner e menu de slots).

## O que mudou em relação ao original (arquivo `camel51_mutirao_v1.02.asm`)
- `.org 0x8000`: kernel no slot 0 (8000-9956, 6487 bytes). O slot 1 (A000) não serve porque o arquivo de ajuda ocupa B800-BFFF.
- Memória: dicionário de código em 2000h (RAM, que a placa modificada também enxerga como memória de programa), dados a partir de 6000h, área do usuário em 7B00h (TIB 7A80, pilha de dados 7B80-7BFF, PAD 7C28, pilha LEAVE 7C80-7CFF). 7D00-7FFF continua reservada ao monitor e ao SD.
- `EMIT` e `KEY` voltaram a esperar as flags TI e RI da serial (a versão de James Bowman as tinha desligado para o emulador dele; no hardware real isso perde caracteres).
- Palavra nova `BYE`.

## Testes (`ferramentas/testes/teste_camelforth_v1.01.py`, no emulador com a placa modelada)
Banner, `1 2 + .`, definições com `:`, `DO LOOP`, `IF ELSE THEN`, `RECURSE` (7 FAT = 5040), `VARIABLE`, `CREATE DOES>`, `."` e `S"` dentro de definições, `HEX`/`DECIMAL`, `DUMP`, `.S`, `WORDS`, `BYE` voltando ao monitor: **PASS**.
O fonte em sintaxe as31 foi convertido para o nosso montador por `conv_as31_para_asm51_v1.01.py` (as cells de 16 bits do CamelForth são little-endian: `.drw` vira dois `DB`).

## Pendente (só na placa real)
- Conferir a execução de código a partir da SRAM em 2000-7FFF (depende da modificação S52 + X28C256 do U5).
- Colar texto grande rápido pode perder caracteres (sem controle de fluxo); use envio com atraso por caractere.
- Não incluídas por ora: palavras de I2C, LCD, RTC, SD e BEEP (as do BASIC); dá para criar em Forth com `@P1`/`!P1`.
