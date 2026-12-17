# CamelForth 8051 na placa Mutirão - v1.04 (testado no emulador)

Base: CamelForth for the 8051 v1.6 (c) 1994-1999 Bradford J. Rodriguez, na versão de James Bowman (github.com/jamesbowman/8051forth). Licença **GPL v3** (texto em `LICENSE_GPLv3.txt`): quem receber o binário tem direito ao fonte, que está nesta pasta.

**Documentação completa:** `Manual_CamelForth_Mutirao_v1.02.md/.pdf` (uso, referência de todas as palavras novas, exemplos, erros, limites) e `Listagem_CamelForth_Mutirao_v1.02.md/.pdf` (alterações, gancho, primitivas e código Forth comentados). A listagem do montador do kernel inteiro está em `Listagem_CamelForth_kernel_v1.04.pdf`.

**Numeração:** o arquivo-fonte do kernel é `camel51_mutirao_v1.04.*` e gera a ROM `camelforth_8000_v1.03` (o número do fonte é uma unidade maior que o da ROM, por histórico).

## Como usar
1. Kernel no slot 0: `L 8000` e envie `rom/camelforth_8000_v1.03.bin` por XMODEM-CRC (6600 bytes). O kernel v1.03 tem os **mesmos endereços** do v1.02; só ganhou a procura pela extensão do slot 2.
2. **Extensão da placa** (opcional) no slot 1: `L A000` e envie `rom/camelforth_ext_a000_v1.01.bin` (6076 bytes; o slot 1 só tem 6 KB úteis, A000-B7FF, porque a ajuda do monitor ocupa B800-BFFF; sobram 68 bytes).
3. **Extensão de arquivos** (opcional, precisa da extensão da placa) no slot 2: `P C000 0` (se o slot estiver protegido) e `L C000` com `rom/camelforth_ext2_c000_v1.01.bin` (3476 bytes). **O slot 2 é o do BASIC-52**: BASIC e Forth-com-arquivos não precisam coexistir. Para voltar ao BASIC: `L C000` com `rom/basic52_c000_v1.03.bin` (uns 10 s); o slot 3 (extensão do BASIC) nunca é tocado.
4. Inicie com `B 8000`, ou escolha como slot de partida com `J 0`. Aparece `8051 CamelForth v1.6  18 Aug 1999`. Terminal a 9600 8N1.
5. `BYE` volta ao monitor.

## Novidades da v1.04 (extensão de arquivos, slot 2)
- **`SAVE`** `( a n -- )  SAVE nome.ext`: grava `n` bytes da memória, a partir de `a`, num arquivo da raiz do cartão (FAT16/FAT32; cria ou sobrescreve; o novo é gravado antes de o antigo ser liberado).
- **`KILL nome.ext`**: apaga o arquivo e libera o espaço.
- **`REC` `( -- a n )`**: guarda o que for digitado, sem executar, até uma linha `STOP`; o resultado serve direto para o `SAVE`. Exemplo: `REC`, as linhas do programa, `STOP`, `SAVE PROG.FS`, e depois `SLOAD PROG.FS`.
- Mensagens novas: `nome?`, `SD cheio`, `dir cheio`, `buffer cheio` (e `sem arquivo` também no `KILL`).
- O gancho `EXTINIT` do kernel passou a procurar duas extensões (A000h e C000h). Na ROM v1.03 ele é só um desvio para `EXTINIT2`, no fim do kernel, para que **nenhuma palavra do kernel mude de endereço** (a extensão do slot 1 da v1.01 continua valendo).
- Correção no manual: as **palavras do Forth são sensíveis a maiúsculas** (o manual v1.01 dizia o contrário). Novas armadilhas documentadas: desvios de uns 120 bytes e dados iniciais que não ficam na EEPROM.
- Novo verificador estático `ferramentas/testes/verif_ext_camelforth_v1.01.py`: confere se todo desvio de cada palavra compilada cai numa instrução da própria palavra.

## Novidades da v1.03 (extensão da placa)
- **I2C:** `I2CSTART I2CSTOP I2CPUT I2CGET`.
- **Relógio DS1307/DS3231:** `RTCR RTCW RTCRAW@ RTCRAW! .HORA`.
- **LCD HD44780 via PCF8574:** `LCDINIT LCDPOS LCDCHR LCDTYPE LCD. LCDCLR` (1602, 2002, 2004, 4002, 4004).
- **Buzzer e tempo:** `BEEP ( hz ms -- )`, `MS`, `TONE`.
- **Cartão SD (SPI):** `SDINIT SDREAD SDWRITE`, e sobre FAT16/FAT32 (raiz, nomes 8.3): `FILES` e `SLOAD nome.ext` (executa um arquivo-texto Forth do cartão). Gravar arquivos: veja a extensão de arquivos (v1.04).
- O kernel ganhou o gancho `EXTINIT` no `COLD`: se houver a assinatura `FX` em A003, ele liga o dicionário da extensão. Sem extensão, tudo funciona como na v1.02.

## O que mudou em relação ao original (arquivo `camel51_mutirao_v1.04.asm`)
- `.org 0x8000`: kernel no slot 0 (8000-99C7, 6600 bytes).
- Memória: dicionário de código em 2000h (RAM, que a placa modificada também enxerga como memória de programa), dados a partir de 6000h, área do usuário em 7B00h (TIB 7A80, pilha de dados 7B80-7BFF, PAD 7C28, pilha LEAVE 7C80-7CFF). 7D00-7EFF é o buffer de setor do SD (o mesmo do BASIC).
- `EMIT` e `KEY` voltaram a esperar as flags TI e RI da serial.
- Palavra nova `BYE` e o gancho `EXTINIT` (com `EXTINIT2` no fim).

## Testes (emulador com a placa, o relógio, o LCD e o cartão modelados)
- Kernel (`ferramentas/testes/teste_camelforth_kernel_v1.02.py`, resultado em `resultado_teste_camelforth_kernel_v1.03.txt`): banner, aritmética, definições, `DO LOOP`, `RECURSE`, `CREATE DOES>`, `."`, `S"`, `DUMP`, `.S`, `WORDS`, `BYE`: **PASS** (com o gancho, sem extensões).
- Extensão (`ferramentas/testes/teste_camelforth_ext_v1.01.py`, resultado em `resultado_teste_camelforth_ext_v1.01.txt`): **PASSOU** em todos os itens: `.HORA`, `RTCR`/`RTCW` (BCD), LCD 1602 (posição, número, CR, FF, tipo inválido), `BEEP` (100/440/1000/4000 Hz dentro de 2%, pino termina em zero, erro fora da faixa), `SDINIT`, `SDREAD`, `SDWRITE`, `FILES` e `SLOAD` em FAT16 SDHC e FAT32 SDSC, arquivo inexistente, arquivo com comentários.
- **Extensão de arquivos** (`teste_camelforth_ext2_v1.01.py`, `teste_camelforth_ext2_borda_v1.01.py`, `teste_camelforth_integracao_v1.01.py`; resultado em `resultado_teste_camelforth_ext2_v1.01.txt`): **PASSOU** em FAT16/SDHC e FAT32/SDSC, com verificação independente da FAT depois de cada operação (conteúdo, FAT1 = FAT2, nenhum cluster órfão ou cruzado): `SAVE` de 1300 e 5000 bytes, sobrescrever (menor e maior), arquivo vazio, `KILL`, reaproveitar espaço, `REC` + `SAVE` + `SLOAD`, disco cheio, arquivo maior que o espaço livre, diretório cheio, nome em minúsculas/sem extensão/longo. Integração: kernel, extensão 1, BASIC e extensão 2 carregados por XMODEM pelo monitor, e `SAVE`/`FILES`/`KILL` funcionando. A extensão da placa também foi retestada com o kernel novo: **PASSOU**.
- As extensões foram compiladas pelo próprio CamelForth no emulador (`compila_ext_camelforth_v1.01.py`); os textos-fonte comentados são `ext_mutirao_v1.01.fs` e `ext2_mutirao_v1.01.fs` (compilador da extensão 2: `compila_ext2_camelforth_v1.01.py`).

## Pendente (só na placa real)
- Conferir a execução de código a partir da SRAM em 2000-7FFF (depende da modificação S52 + X28C256 do U5).
- Colar texto grande rápido pode perder caracteres (sem controle de fluxo); use envio com atraso por caractere ou o cartão SD.
- I2C, LCD, relógio, cartão SD real e buzzer ainda não foram vistos em hardware. **Gravar em cartão real: use primeiro um cartão descartável** (nunca testado fora do emulador).
- Terminal real com o `REC` (eco, CR/LF).
