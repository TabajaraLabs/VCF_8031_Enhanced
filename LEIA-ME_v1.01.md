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
