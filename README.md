# VCF 8031 Enhanced — Computador 8031 com monitor, bootloader serial e BASIC-52

Versão em português e aprimorada do kit de computador 8031 do **VCF Southwest** (Raymond Jett / Arcadecomponents), mantida pelo Mutirão Homebrew do [Tabajara Labs](https://tabalabs.com.br).

O projeto original, **intocado e em inglês**, está em [`projeto original/`](projeto%20original/). Aqui estão a tradução e as melhorias.

## O que há de novo

Troque o 8031 por um **AT89S52** e a EPROM por uma **EEPROM X28C256**, com ~9 fios e nenhum componente novo, e a placa passa a ter:

- um **monitor** residente no flash do processador (despejo/edição de memória, desmontador, montador de linha, execução, comparação, busca);
- **carga de programas pela serial** (XMODEM-CRC, 9600 8N1), gravando na EEPROM sem programador;
- **BASIC-52 V1.31** relocado para ser carregado pela serial e iniciar sozinho, mas totalmente independente do monitor: qualquer outro programa ou linguagem pode ser carregado;
- mapa de memória com **32 KB contíguos** de EEPROM (8000–FFFF) em quatro compartimentos de 8 KB.

## Conteúdo

| Pasta/arquivo | Conteúdo |
|---|---|
| `manual_pt/` | **Manual de Montagem e Modificações** em português (tradução do manual original + Apêndice A com a modificação passo a passo) — `.docx` e `.pdf` |
| `rom/` | Imagens prontas: `monitor_mutirao_v1.01` (gravar no AT89S52) e `basic52_c000_v1.01` (carregar por XMODEM com `L C000`) |
| `firmware/` | Fonte comentado do monitor e do BASIC relocado, listagem, PDF didático e `diff` do BASIC |
| `ferramentas/` | Montador MCS-51 (`asm51`) e emulador da placa (`emu51`) em Python, mais roteiros de teste |
| `traducoes/` | READMEs e ReadMes originais traduzidos para o português |
| `projeto original/` | Cópia fiel do projeto original (docs, esquemas, gerbers, placa de expansão, software) |
| `LEIA-ME_v1.01.*` | Guia rápido, uso e como recompilar |

## Começando

1. Leia o [manual em português](manual_pt/Manual_Montagem_8031_PT_v1.02.pdf): Parte 1 (montagem do kit), Parte 2 (informações técnicas) e **Apêndice A** (modificação).
2. Grave `rom/monitor_mutirao_v1.01.hex` no AT89S52 e faça as ligações do Apêndice A.
3. Com o terminal a 9600 8N1, use `L C000` e envie `rom/basic52_c000_v1.01.bin` por XMODEM-CRC.

## Estado e avisos

- O firmware foi validado em **emulador** (monitor completo, XMODEM, EEPROM, BASIC-52 real). A validação na placa física ainda está pendente; veja a seção A.11 do manual.
- `PROG`, `PGM` e `ERASE` do BASIC não devem ser usados (gravariam na EEPROM de onde o código executa). Use o monitor.
- Expansões em CN2 que usam endereços 8000h–FFFFh (como o módulo CamelForth em A000h) conflitam com a EEPROM.
- O BASIC-52 V1.31 vem do repositório 8052AH-BASIC (GPLv3; o cabeçalho informa que o fonte da Intel é de domínio público). A distribuição do código é de responsabilidade do mantenedor.

## Planos futuros

CamelForth recompilado como programa carregável pela serial, Tetris em terminal serial e a aventura *Amazônia*, de Renato Degiovani (porte autorizado).

## Créditos

Projeto original: Raymond Jett, Arcadecomponents.com (VCF Southwest 2023/2024). BASIC-52: Intel; BASIC-51 1.2a: Dan Karmann; CamelForth: Brad Rodriguez.
