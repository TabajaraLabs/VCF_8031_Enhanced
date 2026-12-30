# Placa Mutirão Homebrew — Monitor AT89S52 + X28C256 (v1.10)

Modificação da placa 8031 do Mutirão: AT89S52 no lugar do 8031, EEPROM X28C256 no lugar da 2764, zero componentes novos (só ~9 fios). Programas são carregados pela serial (XMODEM-CRC, 9600 8N1).

## Estrutura da pasta
| Pasta | Conteúdo |
|---|---|
| `manual_pt/` | Manual de Montagem em português; o **Apêndice A** (v1.02) descreve a modificação passo a passo |
| `rom/` | `monitor_mutirao_v1.03.hex/.bin` (gravar no AT89S52); `basic52_c000_v1.03.bin/.hex` (carregar por XMODEM com `L C000`); `ext_mutirao_v1.03.bin/.hex` (extensão do BASIC com cartão SD, `L E000`) |
| `firmware/` | Fontes comentados do monitor e do BASIC relocado, listagem, PDF didático, diff do BASIC |
| `camelforth/` | CamelForth 8051 portado: fonte (as31 e asm51), conversor, licença GPL v3, LEIA-ME próprio; binário em `rom/camelforth_8000_v1.03.bin`, extensão da placa em `rom/camelforth_ext_a000_v1.01.bin` e extensão de arquivos em `rom/camelforth_ext2_c000_v1.01.bin`; manual e listagem comentada |
| `ferramentas/` | `asm51_v1.02.py` (montador), `emu51_v1.02.py` (emulador da placa), `testes/` |

## Uso rápido
1. Gravar `rom/monitor_mutirao_v1.03.hex` no AT89S52 com programador externo.
2. Fazer as ligações do Apêndice A.5/A.6 e conferir continuidade antes de energizar.
3. Terminal 9600 8N1 sem controle de fluxo; aparece o banner do monitor.
4. `L C000` e enviar `rom/basic52_c000_v1.03.bin` por XMODEM-CRC (128 bytes, não 1K); reset: o BASIC inicia sozinho (digite um espaço para o autobaud).

## Recompilar
```
python3 ferramentas/asm51_v1.02.py firmware/monitor_mutirao_v1.03.a51 -o monitor.hex -b monitor.bin -l monitor.lst --size 8192 --fill 0xFF
python3 ferramentas/asm51_v1.02.py firmware/basic52_c000_v1.03.a51 -o basic.hex -b basic.bin --base 0xC000
```

## Estado
Validado apenas em emulador (monitor completo, XMODEM, gravação da EEPROM, BASIC-52 V1.31 relocado). Pendente na placa real: comportamento do S52 com EA=1, execução de código na RAM (2000–7FFF), gravação parcial de página da X28C256. PROG/ERASE do BASIC não devem ser usados.

## Futuro
Tetris, Amazônia (Renato Degiovani).

## Novidades da versão 1.02 (monitor, extensão do BASIC e manuais)

- **Monitor v1.02** (`rom/monitor_mutirao_v1.02.hex/.bin`): depurador (R, N, O, G), proteção de slots (P), CRC (C), carga Intel HEX (I), XMODEM de saída (X), testes de RAM e da placa (Q, Z), troca de baud (Y), **menu de partida com catálogo de slots** (J), **relógio I2C** (@) e **detecção automática de RTC e LCD** no boot.
- **BASIC-52 v1.02** (`rom/basic52_c000_v1.02.hex/.bin`): as rotinas de usuário (UO/UI) foram movidas de 4030h para 7F30h e a faixa 7D00–7FFF da RAM ficou reservada (MTOP = 7CFF), fora do alcance do BASIC. Isso é necessário porque o BASIC apaga a RAM livre a cada linha de programa digitada.
- **Extensão RTC/LCD** (`rom/ext_mutirao_v1.01.hex/.bin`, carregar em E000 com `L E000`): `RTCR`, `RTCW`, `LCDINIT (end) tipo` (1602, 2002, 2004, 4002, 4004), `LCDCLS`, `LCDPOS`, `LCDCHR` e `UO 1` (PRINT para o LCD). O LCD 40x4 usa o bit RW do PCF8574 como E2.
- **Manual do Monitor** (`manual_pt/Manual_Monitor_Mutirao_v1.01.docx/.pdf`) e **guia de cortes por baixo** (`manual_pt/Guia_Cortes_e_Fios_por_Baixo_v1.01.docx/.pdf`), que usa os gerbers para evitar dobrar pinos da EEPROM.
- Fonte comentado: `firmware/Monitor_Mutirao_Fonte_Comentado_v1.02.pdf`.
- Opcionais (RTC, LCD, SD) ficam no conector CN1 (I2C em P1.0/P1.1; SD em P1.2–P1.4 e P3.3, em desenvolvimento). Nada usa o conector de expansão CN2.

## Novidades da versão 1.03

- **Monitor v1.03** (`rom/monitor_mutirao_v1.03.hex/.bin`):
  - **Guarda da área FF80–FFFF** (catálogo de slots, vetores e proteções): as gravações dos comandos E, F, M, W, L e I ali são recusadas com o aviso "FF80-FFFF reservado ao monitor". `P FF80 0` libera até o reset; `P FF80` protege de novo; `P` sem argumentos mostra o estado. J, V, P e Z continuam gravando o catálogo normalmente.
  - **Buzzer opcional em P3.5** (conector CN1): o pino fica em nível baixo no boot e o caractere BEL (07h) apita 1 kHz por 100 ms.
- **Extensão do BASIC v1.02** (`rom/ext_mutirao_v1.02.hex/.bin`): novo comando **`BEEP freq, ms`** (freq 40 a 10239 Hz; ms 0 a 65535; erro de uns 2% na frequência e 3% na duração). (CORREÇÃO na v1.04: o limite real é de 16 comandos de usuário, não 12.) O `BEEP` ocupou o lugar do `LCDCLS`: use **`LCDCHR 12`** para limpar o LCD.
- **BASIC-52 v1.03** (`rom/basic52_c000_v1.03.hex/.bin`): o código é idêntico ao da v1.02. **Correção importante:** o arquivo `basic52_c000_v1.02.bin` saiu com 57344 bytes (incluía o espaço de 0000 a BFFF) e **não deve ser usado**; o `.bin` da v1.03 tem os 8192 bytes certos (C000–DFFF, preenchimento FF). O `.hex` da v1.02 estava correto.
- Buzzer: um disco piezo passivo liga direto no P3.5 (opcionalmente 100 ohms em série); um buzzer magnético precisa de transistor NPN (BC547/2N3904, 1 kohm na base) com diodo 1N4148 em antiparalelo.
- Novos testes: `teste_beep`, `teste_guarda_catalogo`, `teste_carga_basic_ext_beep`.
- O manual de montagem (guia de cortes como apêndice) e o manual do monitor serão atualizados no final do projeto.

Em `rom/` ficam apenas a versão atual e a anterior de cada arquivo.

## Novidades da versão 1.04 — cartão SD

- **Extensão do BASIC v1.03** (`rom/ext_mutirao_v1.03.hex/.bin`, 7168 bytes, carregar em E000 com `L E000`; fonte em `firmware/ext_mutirao_v1.03.a51`): quatro comandos novos, com o nome entre aspas:
  - `SAVE "NOME"` grava o programa BASIC da memória no cartão; `LOAD "NOME"` carrega (substitui o programa atual); `FILES` lista a raiz com os tamanhos em bytes; `KILL "NOME"` apaga. Sem extensão, vale `.BAS`. Nomes 8.3, maiúsculas/minúsculas tanto faz.
  - Arquivos: imagem tokenizada do programa (memória de 0200h até o marcador de fim), só no diretório raiz. FAT16 e FAT32, com ou sem tabela de partições; cartões SDSC e SDHC/SDXC. FAT12 não é aceito (cartões menores que uns 16 MB). Não há nomes longos (VFAT); eles são ignorados na listagem.
  - Mensagens: FILE NOT FOUND, SD CARD I/O, BAD OR TOO BIG PROGRAM (limite de uns 30 KB), NOT A BASIC FILE, DISK FULL, DIRECTORY FULL, NO SD CARD, NO FAT16/FAT32 VOLUME, BAD FILE NAME. Se `LOAD` falhar depois de começar a ler, o programa na memória é apagado (para não ficar lixo).
  - Ao sobrescrever um arquivo o novo é gravado antes de o antigo ser liberado. Se faltar energia no meio de um `SAVE`, o `chkdsk` do PC pode achar clusters perdidos.
  - A data gravada nos arquivos é fixa (01/01/2023).
- **Ligação do SD (opcional, no CN1)**: SCK = P1.2, MOSI = P1.3, MISO = P1.4, CS = P3.3 (I/OINT). Use módulo SD do tipo Arduino (regulador de 3,3 V e adaptador de nível). Confirmar a numeração dos pinos no CN1 na placa. O cartão é reinicializado a cada comando, então pode ser trocado a qualquer hora.
- **Limite de comandos de usuário**: são 16 (tokens 10H–1FH), todos em uso agora: I2CSTART, I2CSTOP, I2CPUT, I2CGET, WRSFR, RDSFR, RTCR, RTCW, LCDINIT, BEEP, LCDPOS, LCDCHR, SAVE, LOAD, FILES, KILL. Nenhum comando antigo foi removido.
- **Testes** (em `ferramentas/testes/`, rodam no emulador com o cartão simulado; `emu51_v1.04.py`, `sdmodel_v1.01.py` e `fatimg_v1.01.py` em `ferramentas/`): `teste_sd_leitura`, `teste_sd_escrita` (salvar, sobrescrever, apagar, reaproveitar espaço; confere cada arquivo e as duas cópias da FAT de forma independente), `teste_sd_dir_cheio`, `teste_sd_disco_cheio`, `teste_sd_basic` (cadeia completa pelo BASIC: SAVE, FILES, NEW, LOAD, LIST, RUN, KILL e erros). Configurações verificadas: FAT16 (2 e 4 setores/cluster, SDHC e SDSC) e FAT32 (1 e 8 setores/cluster). O `harness_sd_v1.01.a51` é o programa de teste das rotinas de SD isoladas.
- Fonte comentado em PDF do monitor continua `Monitor_Mutirao_Fonte_Comentado_v1.03.pdf` (o monitor não mudou).
- Pendentes: validação na placa real (inclusive o cartão físico), manuais (no final), ajuda detalhada em arquivo no slot E000.

## Novidades da versão 1.05 — manuais

- Três manuais em `manual_pt/` (cada um em .docx e .pdf), com nomes de comandos e parâmetros por extenso:
  - `Manual_Montagem_8031_PT_v1.05`: tradução do original + Apêndice A (modificação, opcionais CN1, buzzer, SD) + **Apêndice B** (guia de cortes por baixo, agora integrado).
  - `Manual_BASIC_Mutirao_v1.01`: linguagem BASIC-52 em português e extensões (I2C, SFR, relógio, LCD, BEEP, SD).
  - `Manual_Monitor_Mutirao_v1.02`: todos os comandos do monitor v1.03, guarda de FF80–FFFF, sessões de exemplo, referência rápida.
- As versões antigas dos manuais e o guia de cortes v1.01 foram movidos para `manual_pt/arquivo/`.
- Os scripts que geram os manuais estão em `manual_pt/_work/` (`build_*.py`, `mlib.py`).
- Pendente: ajuda detalhada (`? comando` + arquivo AJUDA em E000) e validação na placa real.

## Novidades da versão 1.06 — ajuda detalhada

- **Monitor v1.04** (`rom/monitor_mutirao_v1.04.hex/.bin`): `? letra` mostra a ajuda detalhada do comando (forma de uso + exemplo), lida de um arquivo na EEPROM; `?` sozinho continua mostrando o resumo (agora mais enxuto, o que liberou ~190 bytes na flash). Sem o arquivo, `? letra` responde "sem ajuda (carregue AJUDA: L B800)".
- **Arquivo de ajuda** (`rom/ajuda_mutirao_v1.01.bin`, 2048 bytes): carregar uma vez com `L B800` (XMODEM-CRC, 16 blocos). Ocupa os últimos 2 KB do slot 1 (B800–BFFF). Não coube no slot E000 (só 944 bytes livres depois da extensão do BASIC, e o texto tem 1844). Formato: registros `letra + texto ASCII + 00`, fim no primeiro FFh. Gerado por `firmware/ajuda.py` (editável; `ajuda_mutirao_v1.01.txt` é a referência legível).
- Testes novos: `teste_ajuda` (com e sem arquivo, letras minúsculas, não-letras) e `teste_ajuda_xmodem` (carga real por XMODEM e conferência de CRC). Regressão do monitor (menu, guarda, XMODEM, montador, desmontador, catálogo) passou.
- Manuais atualizados: Manual de Montagem v1.04 e Manual do Monitor v1.03 (seção 4.7). Os anteriores foram para `manual_pt/arquivo/`.
- Pendente: validação na placa real.

## Novidades da versão 1.07 — CamelForth
- **CamelForth 8051 v1.6** (Brad Rodriguez, GPL v3; versão de James Bowman) portado para o slot 0 (8000-9956, 6487 bytes): `L 8000` com `rom/camelforth_8000_v1.01.bin`, depois `B 8000` (ou `J 0` para partir direto nele). `BYE` volta ao monitor.
- Dicionário de código na RAM em 2000h, dados em 6000h, área do usuário em 7B00h; 7D00-7FFF continua reservada.
- `EMIT` e `KEY` esperam TI/RI (hardware real). Fonte em `camelforth/`, convertido da sintaxe as31 para o nosso montador por script.
- Teste no emulador (`ferramentas/testes/teste_camelforth_v1.01.py`): PASS. Pendente na placa real: execução de código na SRAM 2000-7FFF.
- Detalhes: `camelforth/LEIA-ME_camelforth_v1.02.md`.

## Novidades da versão 1.08 — extensão do CamelForth
- **Extensão da placa para o CamelForth** (slot 1, `L A000` com `rom/camelforth_ext_a000_v1.01.bin`, 6076 bytes): I2C (`I2CSTART I2CSTOP I2CPUT I2CGET`), relógio (`RTCR RTCW .HORA`), LCD (`LCDINIT LCDPOS LCDCHR LCDTYPE LCD. LCDCLR`), `BEEP ( hz ms -- )`, `MS`, e cartão SD: `SDINIT SDREAD SDWRITE`, `FILES` e `SLOAD nome.ext` (FAT16/FAT32, raiz, 8.3). Sem `SAVE`/`KILL` em Forth.
- Kernel v1.02 (`rom/camelforth_8000_v1.02.bin`, 6540 bytes) com o gancho que liga a extensão; sem extensão funciona como antes.
- Documentação nova em `camelforth/`: `Manual_CamelForth_Mutirao_v1.01` (manual detalhado em português) e `Listagem_CamelForth_Mutirao_v1.01` (código comentado), mais `Listagem_CamelForth_kernel_v1.03.pdf` (listagem do montador).
- Testes no emulador: todos passaram (veja `camelforth/LEIA-ME_camelforth_v1.03.md`). Nada disso foi visto em hardware real ainda.

## Novidades da versão 1.09 — arquivos no CamelForth
- **Extensão de arquivos do CamelForth** (slot 2, `P C000 0` e `L C000` com `rom/camelforth_ext2_c000_v1.01.bin`, 3476 bytes): `SAVE` (grava uma faixa de memória num arquivo do cartão), `KILL` (apaga) e `REC` (grava o que for digitado até `STOP`, para o `SAVE`). FAT16 e FAT32, SDHC e SDSC; sobrescrever grava o novo antes de liberar o antigo.
- **BASIC ou Forth no slot 2:** o slot 2 é o do BASIC-52; o Forth-com-arquivos ocupa o lugar dele e os dois **não precisam estar na EEPROM juntos**. Para voltar ao BASIC: `L C000` com `rom/basic52_c000_v1.03.bin` (uns 10 s). O slot 3 (extensão do BASIC) nunca é tocado.
- Kernel (`rom/camelforth_8000_v1.03.bin`, 6600 bytes): os **mesmos endereços** do v1.02 (a extensão do slot 1 não precisa ser recompilada); o gancho agora procura extensões em A000h e C000h.
- Manual novo: `camelforth/Manual_CamelForth_Mutirao_v1.02` (corrige que as palavras do Forth são **sensíveis a maiúsculas**; novas armadilhas dos desvios de 120 bytes). Listagem: `Listagem_CamelForth_Mutirao_v1.02` e `Listagem_CamelForth_kernel_v1.04.pdf`. Detalhes: `camelforth/LEIA-ME_camelforth_v1.04.md`.
- Testes no emulador (FAT16/SDHC, FAT32/SDSC, disco cheio, diretório cheio, carga completa pelo monitor): todos passaram, com verificação independente da FAT. **Nunca testado em cartão real:** use primeiro um cartão descartável.

## Novidades da versão 1.10
- Manual de montagem v1.05: o diodo D1 (circuito de reset) passa a ser indicado só como **1N4148** (antes "1N914 / 1N4148"), na lista de peças e no passo de montagem. O esquema original do autor (`projeto original/Schematics/Schematic_VCF-8031 Reset.pdf`) traz "1N4048", um erro de digitação; o arquivo original não foi alterado.
