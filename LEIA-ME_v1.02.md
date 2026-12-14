# Placa Mutirão Homebrew — Monitor AT89S52 + X28C256 (v1.01)

Modificação da placa 8031 do Mutirão: AT89S52 no lugar do 8031, EEPROM X28C256 no lugar da 2764, zero componentes novos (só ~9 fios). Programas são carregados pela serial (XMODEM-CRC, 9600 8N1).

## Estrutura da pasta
| Pasta | Conteúdo |
|---|---|
| `manual_pt/` | Manual de Montagem em português; o **Apêndice A** (v1.02) descreve a modificação passo a passo |
| `rom/` | `monitor_mutirao_v1.01.hex/.bin` (gravar no AT89S52); `basic52_c000_v1.01.bin/.hex` (carregar por XMODEM com `L C000`) |
| `firmware/` | Fontes comentados do monitor e do BASIC relocado, listagem, PDF didático, diff do BASIC |
| `ferramentas/` | `asm51_v1.02.py` (montador), `emu51_v1.02.py` (emulador da placa), `testes/` |

## Uso rápido
1. Gravar `rom/monitor_mutirao_v1.01.hex` no AT89S52 com programador externo.
2. Fazer as ligações do Apêndice A.5/A.6 e conferir continuidade antes de energizar.
3. Terminal 9600 8N1 sem controle de fluxo; aparece o banner do monitor.
4. `L C000` e enviar `rom/basic52_c000_v1.01.bin` por XMODEM-CRC (128 bytes, não 1K); reset: o BASIC inicia sozinho (digite um espaço para o autobaud).

## Recompilar
```
python3 ferramentas/asm51_v1.02.py firmware/monitor_mutirao_v1.01.a51 -o monitor.hex -b monitor.bin -l monitor.lst --size 8192 --fill 0xFF
python3 ferramentas/asm51_v1.02.py firmware/basic52_c000_v1.01.a51 -o basic.hex -b basic.bin --base 0xC000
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
- Pendentes: cartão SD (SAVE/LOAD/FILES), buzzer em P3.5 com `BEEP`, validação na placa real.

Em `rom/` ficam apenas a versão atual e a anterior de cada arquivo.
