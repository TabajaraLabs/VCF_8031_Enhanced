# CamelForth 8051 na placa Mutirão - v1.03 (testado no emulador)

Base: CamelForth for the 8051 v1.6 (c) 1994-1999 Bradford J. Rodriguez, na versão de James Bowman (github.com/jamesbowman/8051forth). Licença **GPL v3** (texto em `LICENSE_GPLv3.txt`): quem receber o binário tem direito ao fonte, que está nesta pasta.

**Documentação completa:** `Manual_CamelForth_Mutirao_v1.01.md/.pdf` (uso, referência de todas as palavras novas, exemplos, erros, limites) e `Listagem_CamelForth_Mutirao_v1.01.md/.pdf` (alterações, gancho, primitivas e código Forth comentados). A listagem do montador do kernel inteiro está em `Listagem_CamelForth_kernel_v1.03.pdf`.

## Como usar
1. Kernel no slot 0: `L 8000` e envie `rom/camelforth_8000_v1.02.bin` por XMODEM-CRC (6540 bytes).
2. **Extensão da placa** (opcional) no slot 1: `L A000` e envie `rom/camelforth_ext_a000_v1.01.bin` (6076 bytes; o slot 1 só tem 6 KB úteis, A000-B7FF, porque a ajuda do monitor ocupa B800-BFFF; sobram 68 bytes).
3. Inicie com `B 8000`, ou escolha como slot de partida com `J 0`. Aparece `8051 CamelForth v1.6  18 Aug 1999`. Terminal a 9600 8N1.
4. `BYE` volta ao monitor.

## Novidades da v1.03 (extensão da placa)
- **I2C:** `I2CSTART I2CSTOP I2CPUT I2CGET`.
- **Relógio DS1307/DS3231:** `RTCR RTCW RTCRAW@ RTCRAW! .HORA`.
- **LCD HD44780 via PCF8574:** `LCDINIT LCDPOS LCDCHR LCDTYPE LCD. LCDCLR` (1602, 2002, 2004, 4002, 4004).
- **Buzzer e tempo:** `BEEP ( hz ms -- )`, `MS`, `TONE`.
- **Cartão SD (SPI):** `SDINIT SDREAD SDWRITE`, e sobre FAT16/FAT32 (raiz, nomes 8.3): `FILES` e `SLOAD nome.ext` (executa um arquivo-texto Forth do cartão). **Não grava arquivos** (sem `SAVE`/`KILL`).
- O kernel ganhou o gancho `EXTINIT` no `COLD`: se houver a assinatura `FX` em A003, ele liga o dicionário da extensão. Sem extensão, tudo funciona como na v1.02.

## O que mudou em relação ao original (arquivo `camel51_mutirao_v1.03.asm`)
- `.org 0x8000`: kernel no slot 0 (8000-998B, 6540 bytes).
- Memória: dicionário de código em 2000h (RAM, que a placa modificada também enxerga como memória de programa), dados a partir de 6000h, área do usuário em 7B00h (TIB 7A80, pilha de dados 7B80-7BFF, PAD 7C28, pilha LEAVE 7C80-7CFF). 7D00-7EFF é o buffer de setor do SD (o mesmo do BASIC).
- `EMIT` e `KEY` voltaram a esperar as flags TI e RI da serial.
- Palavra nova `BYE` e o gancho `EXTINIT`.

## Testes (emulador com a placa, o relógio, o LCD e o cartão modelados)
- Kernel (`ferramentas/testes/teste_camelforth_kernel_v1.02.py`): banner, aritmética, definições, `DO LOOP`, `RECURSE`, `CREATE DOES>`, `."`, `S"`, `DUMP`, `.S`, `WORDS`, `BYE`: **PASS** (com o gancho, sem extensão no slot 1).
- Extensão (`ferramentas/testes/teste_camelforth_ext_v1.01.py`, resultado em `resultado_teste_camelforth_ext_v1.01.txt`): **PASSOU** em todos os itens: `.HORA`, `RTCR`/`RTCW` (BCD), LCD 1602 (posição, número, CR, FF, tipo inválido), `BEEP` (100/440/1000/4000 Hz dentro de 2%, pino termina em zero, erro fora da faixa), `SDINIT`, `SDREAD`, `SDWRITE`, `FILES` e `SLOAD` em FAT16 SDHC e FAT32 SDSC, arquivo inexistente, arquivo com comentários.
- A extensão foi compilada pelo próprio CamelForth no emulador (`compila_ext_camelforth_v1.01.py`); o texto-fonte comentado é `ext_mutirao_v1.01.fs`.

## Pendente (só na placa real)
- Conferir a execução de código a partir da SRAM em 2000-7FFF (depende da modificação S52 + X28C256 do U5).
- Colar texto grande rápido pode perder caracteres (sem controle de fluxo); use envio com atraso por caractere ou o cartão SD.
- I2C, LCD, relógio, cartão SD real e buzzer ainda não foram vistos em hardware.
