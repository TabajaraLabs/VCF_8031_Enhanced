# Placa Mutirão Homebrew — Monitor AT89S52 + X28C256 (v1.03)

Modificação da placa 8031 do Mutirão: AT89S52 no lugar do 8031, EEPROM X28C256 no lugar da 2764, zero componentes novos (só ~9 fios). Programas são carregados pela serial (XMODEM-CRC, 9600 8N1).

## Estrutura da pasta
| Pasta | Conteúdo |
|---|---|
| `manual_pt/` | Manual de Montagem em português; o **Apêndice A** (v1.02) descreve a modificação passo a passo |
| `rom/` | `monitor_mutirao_v1.03.hex/.bin` (gravar no AT89S52); `basic52_c000_v1.03.bin/.hex` (carregar por XMODEM com `L C000`); `ext_mutirao_v1.02.bin/.hex` (extensão do BASIC, `L E000`) |
| `firmware/` | Fontes comentados do monitor e do BASIC relocado, listagem, PDF didático, diff do BASIC |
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
CamelForth como programa carregável, Tetris, Amazônia (Renato Degiovani).

## Novidades da versão 1.02 (monitor, extensão do BASIC e manuais)

- **Monitor v1.02** (`rom/monitor_mutirao_v1.02.hex/.bin`): depurador (R, N, O, G), proteção de slots (P), CRC (C), carga Intel HEX (I), XMODEM de saída (X), testes de RAM e da placa (Q, Z), troca de baud (Y), **menu de partida com catálogo de slots** (J), **relógio I2C** (@) e **detecção automática de RTC e LCD** no boot.
- **BASIC-52 v1.02** (`rom/basic52_c000_v1.02.hex/.bin`): as rotinas de usuário (UO/UI) foram movidas de 4030h para 7F30h e a faixa 7D00–7FFF da RAM ficou reservada (MTOP = 7CFF), fora do alcance do BASIC. Isso é necessário porque o BASIC apaga a RAM livre a cada linha de programa digitada.
- **Extensão RTC/LCD** (`rom/ext_mutirao_v1.01.hex/.bin`, carregar em E000 com `L E000`): `RTCR`, `RTCW`, `LCDINIT (end) tipo` (1602, 2002, 2004, 4002, 4004), `LCDCLS`, `LCDPOS`, `LCDCHR` e `UO 1` (PRINT para o LCD). O LCD 40x4 usa o bit RW do PCF8574 como E2.
- **Manual do Monitor** (`manual_pt/Manual_Monitor_Mutirao_v1.01.docx/.pdf`) e **guia de cortes por baixo** (`manual_pt/Guia_Cortes_e_Fios_por_Baixo_v1.01.docx/.pdf`), que usa os gerbers para evitar dobrar pinos da EEPROM.
- Fonte comentado: `firmware/Monitor_Mutirao_Fonte_Comentado_v1.02.pdf`.
- Opcionais (RTC, LCD, SD) ficam no conector CN1 (I2C em P1.0/P1.1; SD em P1.2–P1.4 e P3.3, em desenvolvimento). Nada usa o conector de expansão CN2.
- Pendentes: cartão SD (SAVE/LOAD/FILES) e validação na placa real.

## Novidades da versão 1.03

- **Monitor v1.03** (`rom/monitor_mutirao_v1.03.hex/.bin`):
  - **Guarda da área FF80–FFFF** (catálogo de slots, vetores e proteções): as gravações dos comandos E, F, M, W, L e I ali são recusadas com o aviso "FF80-FFFF reservado ao monitor". `P FF80 0` libera até o reset; `P FF80` protege de novo; `P` sem argumentos mostra o estado. J, V, P e Z continuam gravando o catálogo normalmente.
  - **Buzzer opcional em P3.5** (conector CN1): o pino fica em nível baixo no boot e o caractere BEL (07h) apita 1 kHz por 100 ms.
- **Extensão do BASIC v1.02** (`rom/ext_mutirao_v1.02.hex/.bin`): novo comando **`BEEP freq, ms`** (freq 40 a 10239 Hz; ms 0 a 65535; erro de uns 2% na frequência e 3% na duração). O BASIC-52 só aceita 12 comandos de usuário, então o `BEEP` ocupou o lugar do `LCDCLS`: use **`LCDCHR 12`** para limpar o LCD.
- **BASIC-52 v1.03** (`rom/basic52_c000_v1.03.hex/.bin`): o código é idêntico ao da v1.02. **Correção importante:** o arquivo `basic52_c000_v1.02.bin` saiu com 57344 bytes (incluía o espaço de 0000 a BFFF) e **não deve ser usado**; o `.bin` da v1.03 tem os 8192 bytes certos (C000–DFFF, preenchimento FF). O `.hex` da v1.02 estava correto.
- Buzzer: um disco piezo passivo liga direto no P3.5 (opcionalmente 100 ohms em série); um buzzer magnético precisa de transistor NPN (BC547/2N3904, 1 kohm na base) com diodo 1N4148 em antiparalelo.
- Novos testes: `teste_beep`, `teste_guarda_catalogo`, `teste_carga_basic_ext_beep`.
- O manual de montagem (guia de cortes como apêndice) e o manual do monitor serão atualizados no final do projeto, depois do cartão SD.

Em `rom/` ficam apenas a versão atual e a anterior de cada arquivo.
