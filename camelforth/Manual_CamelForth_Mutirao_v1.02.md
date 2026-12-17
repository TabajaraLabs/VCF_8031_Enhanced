# CamelForth na Placa Mutirão — Manual do usuário (v1.02)

Este manual descreve o **CamelForth 8051 v1.6** (Brad Rodriguez, licença GPL v3) portado para a Placa Mutirão Homebrew, mais a **extensão da placa** (I2C, relógio, LCD, cartão SD com FAT16/FAT32, buzzer) e a **extensão de arquivos** (`SAVE`, `KILL`, `REC`: grava arquivos no cartão). Tudo foi verificado **no emulador**; a placa ainda não está montada (veja a seção 12).

---

## 1. O que você ganha

- Um Forth completo (interpretador, compilador, ~235 palavras) rodando na própria placa, pela serial a 9600 8N1.
- Código compilado como sub-rotinas nativas do 8051 (*subroutine threaded*), portanto bem mais rápido que um Forth interpretado.
- **Extensão da placa** (slot 1): `I2CSTART`, `I2CSTOP`, `I2CPUT`, `I2CGET` (barramento I2C), `RTCR`/`RTCW` (relógio DS1307/DS3231), `LCDINIT`, `LCDPOS`, `LCDCHR`, `LCDTYPE`, `LCD.`, `LCDCLR` (LCD com PCF8574), `BEEP`, `MS`, `SDINIT`, `SDREAD`, `SDWRITE`, `FILES` e `SLOAD` (cartão SD).
- **Extensão de arquivos** (slot 2): `SAVE`, `KILL` e `REC` gravam e apagam arquivos no cartão (FAT16/FAT32). Com ela, o ciclo completo funciona: `REC` digita o programa, `SAVE` guarda, `SLOAD` carrega depois.

## 2. Instalação

Três peças, em três slots da EEPROM X28C256:

| Peça | Arquivo | Slot | Comando no monitor |
|---|---|---|---|
| Kernel do CamelForth | `rom/camelforth_8000_v1.03.bin` (ou `.hex`) | 0 (8000h) | `L 8000` (XMODEM-CRC) |
| Extensão da placa | `rom/camelforth_ext_a000_v1.01.bin` (ou `.hex`) | 1 (A000h) | `L A000` |
| Extensão de arquivos | `rom/camelforth_ext2_c000_v1.01.bin` (ou `.hex`) | 2 (C000h) | `P C000 0` e depois `L C000` |

O kernel funciona sozinho. A extensão da placa (slot 1) é opcional, e a extensão de arquivos (slot 2) só funciona **junto com a do slot 1** (ela usa as rotinas de SD e FAT dela). Ao iniciar, o CamelForth procura a assinatura das extensões (veja a seção 11): quem não estiver lá simplesmente não aparece no dicionário.

> O kernel v1.03 usa os mesmos endereços do v1.02. Quem já tem o kernel v1.02 e a extensão do slot 1 gravados **continua com eles**: só o kernel novo sabe procurar a extensão do slot 2, então para usar `SAVE`, `KILL` e `REC` é preciso gravar o kernel v1.03.

**Atenção ao slot 1:** o arquivo de ajuda do monitor ocupa B800–BFFF, portanto o slot 1 só tem **6 KB úteis (A000–B7FF)**. A extensão da placa usa 6076 bytes e sobram **68 bytes**. Se for carregar outro programa no slot 1, ele apaga a extensão.

### BASIC ou Forth: a escolha do slot 2

O slot 2 (C000h) é o do **BASIC-52**, que é também o slot de partida padrão da placa. A extensão de arquivos do Forth ocupa o lugar dele. **Os dois não precisam estar na EEPROM ao mesmo tempo**, e trocar leva uns 10 segundos:

| Para usar | Carregue em C000h | Em seguida |
|---|---|---|
| **Forth com arquivos** | `camelforth_ext2_c000_v1.01.bin` (`P C000 0`, depois `L C000`) | `B 8000` (ou `J 0` para o Forth iniciar sozinho) |
| **BASIC** | `basic52_c000_v1.03.bin` (`L C000`) | reset (o BASIC é o slot padrão) |

O slot 3 (extensão do BASIC, E000h) **não é tocado** e continua válido: quando o BASIC volta, ele volta completo, com `SAVE`/`LOAD`/`FILES`/`KILL` do BASIC, `BEEP` e o resto. Se o slot 2 tiver o BASIC, o Forth sobe normalmente e simplesmente não tem `SAVE`/`KILL`/`REC` (as palavras de leitura, `FILES` e `SLOAD`, continuam funcionando).

Se o monitor recusar a gravação em C000 (`slot PROTEGIDO`), use `P C000 0` para liberar o slot e repita o `L C000`. `P` sem argumentos mostra o estado dos slots.

### Como iniciar

- No monitor: `B 8000` (inicia o CamelForth), ou `J 0` para ele ser iniciado automaticamente ao ligar.
- Aparece o banner `8051 CamelForth v1.6  18 Aug 1999` e o prompt. Cada linha terminada em Enter é interpretada; `ok` aparece quando termina.
- **`BYE`** volta ao monitor (reinicia o monitor: banner e menu de slots).

### Carregar arquivos pela serial

Use um terminal que envie **um caractere por vez com pequena pausa** (ou uma linha por vez). O CamelForth não faz controle de fluxo: se o terminal despejar o arquivo de uma vez, caracteres se perdem enquanto uma linha é compilada. Para programas grandes, use o cartão SD e `SLOAD` (seção 8).

## 3. Mapa de memória

| Região | Uso |
|---|---|
| 0000–1FFF | flash interna do AT89S52 (monitor) |
| 2000–3FFF | RAM para código Forth do usuário (`IDP` começa em 2000h; é código executável; o código cresce para cima e pode invadir 4000h se for muito grande) |
| 4000–5FFE | usado pelo `REC` como buffer do texto digitado (8190 bytes), enquanto ele roda; o resultado fica ali até o `SAVE` |
| 6000–79FF | RAM de dados do usuário (`HERE`/`DP` começa em 6000h; variáveis das extensões ficam no início, até uns 6110h) |
| 7A80–7AFF | TIB (buffer de entrada de linha) |
| 7B00–7B15 | área do usuário (`>IN`, `BASE`, `STATE`, `DP`, `LATEST`, `IDP`…) |
| 7B80–7BFF | pilha de parâmetros |
| 7C00–7C4F | HOLD/PAD |
| 7C80–7CFF | pilha do `LEAVE` |
| 7D00–7EFF | buffer de setor do SD (`SDBUF`; é o mesmo do BASIC) |
| 8000–99C7 | **kernel do CamelForth** (slot 0; 6600 bytes) |
| A000–B7FF | **extensão da placa** (slot 1) |
| B800–BFFF | arquivo de ajuda do monitor |
| C000–CD93 | **extensão de arquivos** (slot 2; 3476 bytes; ocupa o lugar do BASIC; o resto do slot, até DFFF, fica livre) |
| E000–FFFF | slot 3: extensão do BASIC (não é tocada pelo Forth) |
| FF80–FFEF | catálogo de slots do monitor |

A RAM de 2000–7FFF é vista tanto como código quanto como dados (é a modificação do U5 já descrita no manual de montagem), por isso o Forth compila para ela e executa de lá. **Tudo o que você definir na RAM some ao desligar.** Para guardar um programa, mantenha o texto no cartão SD (seção 8) ou no seu computador.

## 4. Fundamentos rápidos de Forth

Forth usa a **notação pós-fixa**: os números vão para uma pilha e as palavras operam sobre ela.

```
1 2 + .          \ coloca 1 e 2, soma, imprime 3
: QUADRADO DUP * ;   \ define uma palavra nova
7 QUADRADO .     \ imprime 49
```

- Uma palavra é qualquer sequência de caracteres sem espaço. **Neste CamelForth maiúsculas e minúsculas fazem diferença nas palavras**: as palavras do Forth são em MAIÚSCULAS (`dup` dá `dup?`; escreva `DUP`). Nomes de **arquivo** no cartão, esses sim, tanto faz.
- `( a b -- c )` descreve o efeito na pilha: o que a palavra consome e o que deixa (o topo é o da direita).
- Base numérica padrão: decimal. `HEX` e `DECIMAL` mudam. Números de 16 bits (−32768..32767, ou 0..65535 sem sinal).
- Números de 32 bits ("duplos") ficam na pilha como **`lo hi`** (parte alta no topo).
- Controle de fluxo (só dentro de definições `: ... ;`): `IF ELSE THEN`, `BEGIN UNTIL`, `BEGIN WHILE REPEAT`, `limite inicio DO ... LOOP` (use `I` para o índice), `LEAVE`, `RECURSE`, `EXIT`.
- Variáveis e constantes: `VARIABLE V  5 V !  V @ .`; `100 CONSTANT CEM`.
- Textos: `." texto"` e `S" texto"` só dentro de definições.
- `WORDS` lista o dicionário; `.S` mostra a pilha; `HEX 6000 20 DUMP` mostra memória.
- Comentários: `( texto )` e `\ até o fim da linha`.

### Armadilhas deste CamelForth

1. **`I` depois de `>R` dentro de um DO..LOOP dá resultado errado** (neste Forth o `I` lê o topo da pilha de retorno). Use uma variável, ou faça o `>R` antes do `DO`.
2. **Não existem `?DO`, `PICK`, `ROLL`, `2>R`, `D+`.** A extensão define `D+`. Para `?DO`, escreva `?DUP IF 0 DO ... LOOP THEN`.
3. Cada linha deve ter menos de 80 caracteres.
4. `."` e `S"` não funcionam fora de definições.
5. Se um erro acontecer no meio de uma definição, o Forth mostra `palavra?` e volta ao modo de interpretação; refaça a definição inteira.
6. Se esquecer o `DECIMAL` depois de usar `HEX`, os números seguintes saem errados (aconteceu até comigo ao compilar a extensão).
7. **Os desvios são curtos**: `IF`, `ELSE`, `THEN`, `BEGIN`, `WHILE`, `REPEAT`, `UNTIL`, `DO` e `LOOP` só alcançam uns **120 bytes** de código compilado (cada chamada de palavra ocupa 3 bytes, cada número 5). Se o trecho entre o `IF` e o `THEN` (ou o corpo de um laço) for maior que isso, o salto vai parar no lugar errado e o Forth reinicia **sem avisar**. Quebre a palavra em palavras menores. Foi o que mais custou na extensão de arquivos (veja a seção 11).
8. **Dados iniciais não ficam gravados**: `CREATE TAB 1 C, 2 C,` guarda os valores na RAM, que se perde. Em um programa que será compilado na EEPROM (seção 11), use só `VARIABLE`, `ALLOT` e números dentro das palavras.

## 5. Pinos usados (conector CN1)

| Função | Pino do 8051 | CN1 |
|---|---|---|
| SDA (I2C) | P1.0 | I/O0 |
| SCL (I2C) | P1.1 | I/O1 |
| SCK (SPI/SD) | P1.2 | I/O2 |
| MOSI (SPI/SD) | P1.3 | I/O3 |
| MISO (SPI/SD) | P1.4 | I/O4 |
| CS do cartão SD | P3.3 | I/OINT |
| Buzzer | P3.5 | T1 (ou o transistor da modificação do buzzer) |

Dispositivos I2C: relógio DS1307/DS3231 no endereço **68h**; LCD com módulo PCF8574 no endereço **27h** (ou 3Fh). Fiação do PCF8574: P0=RS, P1=RW (E2 nos LCDs 40×4), P2=E, P3=luz, P4–P7=D4–D7. É a mesma da extensão do BASIC, então o mesmo hardware serve aos dois.

> I2C e SD compartilham a porta 1, mas usam bits diferentes. Mesmo assim, não ligue o SD e o relógio com fios longos; use resistores de pull-up de 4,7 kΩ em SDA e SCL.

## 6. Referência das palavras da extensão

### 6.1 I2C

| Palavra | Pilha | Descrição |
|---|---|---|
| `I2CSTART` | `( -- )` | gera a condição START (ou START repetido) |
| `I2CSTOP` | `( -- )` | gera a condição STOP |
| `I2CPUT` | `( c -- nak )` | envia um byte; devolve **0** se o dispositivo deu ACK, **−1** se NAK |
| `I2CGET` | `( nak -- c )` | lê um byte; com `nak` diferente de zero envia NAK (use no último byte) |

Exemplo — ler o registrador 0 do relógio à mão:
```
I2CSTART 208 I2CPUT DROP  0 I2CPUT DROP
I2CSTART 209 I2CPUT DROP  -1 I2CGET I2CSTOP .
```
(208 = D0h = endereço 68h para escrita; 209 = D1h = leitura.)

### 6.2 Relógio (DS1307 / DS3231)

| Palavra | Pilha | Descrição |
|---|---|---|
| `RTCR` | `( reg -- n )` | lê o registrador; nos registradores 0 a 6 converte de BCD |
| `RTCW` | `( n reg -- )` | grava; nos registradores 0 a 6 converte para BCD |
| `RTCRAW@` | `( reg -- b )` | leitura bruta |
| `RTCRAW!` | `( b reg -- )` | gravação bruta |
| `.2D` | `( n -- )` | imprime com 2 dígitos |
| `.HORA` | `( -- )` | imprime `hh:mm:ss` |

Registradores: 0 segundos, 1 minutos, 2 horas, 3 dia da semana, 4 dia, 5 mês, 6 ano (dois dígitos). Registradores 7 em diante não são convertidos (RAM do DS1307 ou controle do DS3231). Se o relógio não responder, aparece `RTC?`.

Ajustar o relógio para 16/12/26 22:30:00:
```
26 6 RTCW  12 5 RTCW  16 4 RTCW  22 2 RTCW  30 1 RTCW  0 0 RTCW
.HORA
```
Observações: o bit CH (relógio parado) do registrador 0 e os bits de 12/24 h do registrador 2 são mascarados na leitura (modo 24 horas). Gravar `0 0 RTCW` também liga o DS1307, se estava parado.

### 6.3 LCD

| Palavra | Pilha | Descrição |
|---|---|---|
| `LCDINIT` | `( end7 tipo -- )` | inicia o LCD. `tipo` = colunas×100 + linhas: **1602, 2002, 2004, 4002, 4004** |
| `LCDCLR` | `( -- )` | limpa a tela e volta ao canto |
| `LCDPOS` | `( linha coluna -- )` | posiciona o cursor (mesma ordem do BASIC) |
| `LCDCHR` | `( c -- )` | escreve um caractere (13 = próxima linha, 12 = limpa, 10 é ignorado) |
| `LCDTYPE` | `( a u -- )` | escreve `u` caracteres de `a` |
| `LCD.` | `( n -- )` | escreve um número com sinal e um espaço |

Exemplo:
```
39 1602 LCDINIT                      \ 39 = 27h
: OLA  S" OLA MUTIRAO" LCDTYPE ;  OLA
1 0 LCDPOS  -123 LCD.
```
Ao passar do fim da linha o texto continua na linha seguinte. Nos LCDs 40×4 (4004) há dois controladores HD44780; o RW do PCF8574 faz o papel do segundo E. Se o LCD não responder (nenhum ACK), aparece `LCD?`; tipo inválido dá `LCD tipo?`.

> O Forth não tem saída redirecionável: `.` e `TYPE` continuam indo para a serial. Para mandar números ao LCD use `LCD.`, e texto com `LCDTYPE`.

### 6.4 Buzzer e tempo

| Palavra | Pilha | Descrição |
|---|---|---|
| `BEEP` | `( hz ms -- )` | toca `hz` Hz por `ms` ms em P3.5 (faixa **40 a 10239 Hz**; fora dela aparece `BEEP?`) |
| `MS` | `( u -- )` | espera `u` milissegundos (a 11,0592 MHz) |
| `TONE` | `( iters n -- )` | primitiva de baixo nível: `n` inversões do pino, meio período = `iters`×2 ciclos |

`hz × ms` deve ser menor que cerca de 32 milhões (por exemplo 10000 Hz por até 3 s). Medido no emulador: 440 Hz → 440,1; 1000 Hz → 1003,9; 4000 Hz → 4078; 100 Hz → 99,7 (erro de até 2%). O pino termina sempre em nível baixo. `MS` e `BEEP` não usam interrupções.

```
440 200 BEEP  880 200 BEEP  1000 MS  1760 100 BEEP
```

### 6.5 Cartão SD (modo SPI)

| Palavra | Pilha | Descrição |
|---|---|---|
| `SDINIT` | `( -- )` | inicia o cartão (CMD0, CMD8, ACMD41, CMD58; SDHC ou SDSC) |
| `SDREAD` | `( lo hi addr -- )` | lê o **setor** `hi:lo` (32 bits) para os 512 bytes a partir de `addr` |
| `SDWRITE` | `( lo hi addr -- )` | grava 512 bytes de `addr` no setor `hi:lo` |
| `SDBUF` | `( -- a )` | endereço do buffer de setor (7D00h) |

`SDREAD`, `SDWRITE`, `FILES` e `SLOAD` chamam `SDINIT` sozinhos na primeira vez; chame `SDINIT` de novo se trocar o cartão. Erros: `SD sem cartao`, `SD init`, `SD dado`, `SD rd`, `SD wr`, `SD wr?`.

> **Cuidado com `SDWRITE`**: ele grava setores crus, sem olhar o sistema de arquivos. Gravar no setor 0 ou nos setores da FAT destrói o cartão. Aponte-o só para um cartão de testes.

Exemplo: ver o setor 0 (MBR):
```
0 0 28672 SDREAD  28672 64 DUMP     \ 28672 = 7000h
```

### 6.6 Arquivos (FAT16 e FAT32)

| Palavra | Pilha | Descrição |
|---|---|---|
| `FILES` | `( -- )` | lista a pasta raiz: nome, extensão e tamanho em bytes |
| `SLOAD` | `SLOAD nome.ext` | lê o arquivo-texto e o executa linha por linha, como se fosse digitado |

- Aceita cartão com ou sem MBR, FAT16 e FAT32, SDHC e SDSC, qualquer número de setores por cluster.
- Só a **pasta raiz**; nomes **8.3** (sem nomes longos; entradas de nome longo são ignoradas). Maiúsculas/minúsculas tanto faz.
- Cada linha do arquivo deve ter **menos de 99 caracteres** (senão `linha longa`). Arquivo inexistente: `sem arquivo`.
- Linhas em branco, `\ comentário` e definições com várias linhas funcionam.
- O arquivo é lido pelo buffer `SDBUF`; se o programa carregado também usar `SDREAD`/`SDWRITE`, ele estraga o buffer e o `SLOAD` perde o ponto. Dentro de um arquivo carregado, evite acessar o cartão.
- Para **gravar** arquivos use `SAVE`, `KILL` e `REC` (seção 6.7). `SDWRITE` grava só setores crus.

Exemplo: crie no computador o arquivo `TESTE.FS` com
```
\ meu primeiro programa
: QUADRADO ( n -- n*n ) DUP * ;
: TABUADA ( -- ) 10 1 DO I QUADRADO . LOOP ;
TABUADA
```
Grave-o na raiz do cartão e, na placa, digite `FILES` e `SLOAD TESTE.FS`.

### 6.7 Gravar e apagar arquivos (extensão de arquivos, slot 2)

| Palavra | Pilha | Descrição |
|---|---|---|
| `SAVE` | `( a n -- )  SAVE nome.ext` | grava **n bytes** da memória, a partir do endereço `a`, no arquivo `nome.ext` da pasta raiz |
| `KILL` | `KILL nome.ext` | apaga o arquivo e libera o espaço dele |
| `REC` | `( -- a n )` | guarda o que você digitar (**sem executar**) até uma linha só com `STOP`; deixa `a n` na pilha, pronto para o `SAVE` |

**Atenção à ordem:** o endereço e o tamanho vêm **antes** do `SAVE`, e o nome vem **depois**, na mesma linha (o `SAVE` lê o nome do texto, como o `SLOAD`).

Exemplos:

```
REC                         \ comece a digitar; nada é executado
: TRIPLO ( n -- n*3 ) 3 * ;
14 TRIPLO .
STOP                        \ fim da gravação
SAVE TRIPLO.FS              \ grava o texto no cartão
SLOAD TRIPLO.FS             \ carrega de volta: imprime 42
```

```
8192 100 SAVE DADOS.BIN     \ grava 100 bytes a partir de 8192 (2000h)
KILL DADOS.BIN              \ apaga
FILES                       \ confere
```

- **Sobrescrever:** se o arquivo já existir, o conteúdo novo é gravado inteiro **antes** de o antigo ser liberado. Se faltar energia no meio, o antigo continua inteiro (o `chkdsk` do PC pode achar clusters perdidos).
- **Arquivo vazio:** `0 0 SAVE VAZIO.TXT` cria um arquivo de 0 bytes.
- **Tamanho:** até 65535 bytes por `SAVE`. O `REC` guarda até **8190 bytes** (se passar, `buffer cheio`; o que foi digitado até ali se perde).
- **`REC` não executa o que você digita.** Para testar o programa, `SAVE` e depois `SLOAD`; ou digite as definições normalmente primeiro e depois repita no `REC`. As linhas gravadas terminam em CR LF, então abrem normalmente no Bloco de Notas.
- No `REC`, a digitação é como no prompt (sem edição além do backspace). Linhas de até 98 caracteres. Se o seu terminal enviar CR+LF, o LF sobrando no início de cada linha é descartado.
- O arquivo vai para a **pasta raiz**, com nome **8.3** (maiúsculas e minúsculas tanto faz no nome; um nome maior é cortado em 8+3, e sem nome dá `nome?`). Data e hora gravadas: 01/01/1980 (a placa não carimba a data).
- FAT16 e FAT32, com ou sem MBR, SDHC e SDSC. As duas cópias da FAT são atualizadas. **O campo de espaço livre do FAT32 (FSInfo) não é atualizado**; o Windows aceita (é só uma dica) e se corrige sozinho.
- Nomes longos (VFAT) de outros arquivos não são tocados. Se você sobrescrever ou apagar um arquivo que tinha nome longo, o nome longo antigo fica como entrada órfã (o Windows a ignora).
- O `SAVE` usa `SDBUF` (7D00h) para ler e escrever setores da FAT e do diretório. **Não deixe dados importantes em 7D00–7EFF** (o endereço `a` do `SAVE` também não deve estar ali).
- Se o cartão encher no meio, `SD cheio`: o espaço já usado é devolvido, e o arquivo não é criado. Diretório raiz FAT16 cheio (512 entradas, ou o que o formatador reservou): `dir cheio`.

## 7. Exemplo completo: relógio no LCD com bipe a cada hora cheia

```
: DOIS ( n -- ) 10 /MOD 48 + LCDCHR 48 + LCDCHR ;
: MOSTRA ( -- )
  0 0 LCDPOS  2 RTCR DOIS 58 LCDCHR 1 RTCR DOIS 58 LCDCHR 0 RTCR DOIS ;
: RELOGIO ( -- )
  39 1602 LCDINIT
  BEGIN
    MOSTRA
    1 RTCR 0= 0 RTCR 0= AND IF 880 300 BEEP THEN
    1000 MS
  AGAIN ;
RELOGIO
```
(É um laço infinito; pare com o reset da placa. `KEY?` pode ser usado para sair ao teclar algo.)

## 8. Guardar programas

A RAM do Forth se perde ao desligar. Opções:

1. **Cartão SD**: mantenha seus programas como arquivos `.FS` na raiz do cartão. É o caminho recomendado. Com a extensão de arquivos você faz tudo na própria placa: `REC` … `STOP`, `SAVE NOME.FS`, e depois `SLOAD NOME.FS`. Também pode criar o arquivo no computador e só usar `SLOAD`.
2. **Colar pela serial** (devagar, uma linha por vez).
3. Para um programa fixo, a extensão poderia ser recompilada com o seu código; veja a seção 11.

Dica para editar: `FILES` mostra o que há no cartão; para alterar um programa, tire o cartão e edite no computador, ou digite de novo com `REC` e grave com o mesmo nome (o antigo é substituído).

## 9. Mensagens de erro

| Mensagem | Significado |
|---|---|
| `palavra?` | palavra desconhecida ou número inválido |
| `RTC?` | o relógio não deu ACK (fiação, endereço, pull-ups) |
| `LCD?` / `LCD tipo?` | LCD sem resposta / tipo inválido (use 1602, 2002, 2004, 4002 ou 4004) |
| `BEEP?` | frequência fora de 40..10239 Hz |
| `SD sem cartao` | o cartão não respondeu ao CMD0 |
| `SD init` | o cartão não saiu do estado *idle* (ACMD41) |
| `SD dado` / `SD rd` | erro de leitura (sem token de dados / comando recusado) |
| `SD wr` / `SD wr?` | comando de escrita recusado / dados recusados |
| `sem arquivo` | `SLOAD` ou `KILL` não achou o nome |
| `nome?` | `SAVE` ou `KILL` sem nome de arquivo |
| `SD cheio` | não há clusters livres suficientes para o `SAVE` (nada é criado) |
| `dir cheio` | a pasta raiz não tem entrada livre |
| `buffer cheio` | o `REC` passou de 8190 bytes |
| `linha longa` | linha do arquivo maior que 98 caracteres |

## 10. Limites e precauções

- O kernel e a extensão não usam interrupções; o timer 1 gera o baud rate.
- Não use o Forth e o BASIC ao mesmo tempo: ambos usam o buffer de setor em 7D00h e partes da RAM alta.
- A EEPROM X28C256 tem o slot 0 (8000–9FFF) ocupado pelo kernel, o slot 1 pela extensão da placa e o slot 2 pela extensão de arquivos. **O slot 2 é o do BASIC**: para voltar ao BASIC, regrave `basic52_c000_v1.03.bin` (veja a seção 2). O slot 3 (extensão do BASIC) nunca é tocado.
- Os vetores de interrupção do monitor saltam para C003, C00B, C013… do slot 2. Com a extensão de arquivos ali isso cai no cabeçalho dela, o que é inofensivo porque o monitor zera `IE` e o Forth não usa interrupções.
- O CamelForth não protege a RAM: `!` num endereço errado pode travar o Forth. `RESET` ou `BYE` recupera.
- **Nunca grave por engano nos endereços 8000 em diante** com `!`/`C!`: isso escreve na EEPROM.

## 11. Como a extensão funciona (para quem quer mexer)

**Gancho no kernel.** O `COLD` do CamelForth chama `EXTINIT` (rotina nova no `camel51_mutirao_v1.04.asm`). Ela procura a assinatura **`F` `X`** em A003h–A004h e, **depois**, em C003h–C004h. Para cada extensão que achar, copia dois ponteiros do cabeçalho para a área do usuário: `LATEST` (base+5 → `U+14`) e `DP` (base+7 → `U+8`). Assim o dicionário de cada extensão passa a continuar o anterior (kernel → slot 1 → slot 2), e as variáveis delas são reservadas na RAM sem conflito. Sem a assinatura, o kernel funciona normalmente. Se o slot 1 não tiver extensão, o slot 2 é ignorado (ele depende do primeiro).

**Como o kernel v1.03 ficou com os mesmos endereços do v1.02.** A rotina `EXTINIT` do v1.02 ocupava 50 bytes (978E–97BF). No v1.03 ela virou um `LJMP EXTINIT2` mais NOPs nos 47 bytes restantes, e o código novo (`EXTINIT2`, em 998C) foi para o **fim** do kernel, depois da última palavra. Assim nenhuma palavra do kernel mudou de endereço, e a extensão do slot 1 já gravada continua válida, sem recompilar.

**Cabeçalho das extensões** (o do slot 1 em A000; o do slot 2 é igual, em C000):

| Endereço | Conteúdo |
|---|---|
| A000 | `LJMP 0000` (se alguém der `B 1`, volta ao monitor) |
| A003 | `'F' 'X'` (assinatura) |
| A005 | `LATEST` (2 bytes, little-endian) |
| A007 | `DP` (2 bytes) |
| A009… | primitivas em assembly e depois as definições em Forth |

**Primitivas em assembly** (`ext_prim_mutirao_v1.01.a51`): `I2CSTART`, `I2CSTOP`, `I2CPUT`, `I2CGET`, `SPIX` (troca um byte SPI), `SDCS`, `MS`, `TONE`. Respeitam as convenções do kernel: DPTR é o topo da pilha, R0 é o ponteiro da pilha, **R6/R7 não podem ser alterados**.

**Palavras em Forth** (`ext_mutirao_v1.01.fs`): foram compiladas pelo **próprio CamelForth rodando no emulador**, com `IDP` apontando para o fim das primitivas e a EEPROM gravável em A000–B7FF; depois o binário (A000 até o `IDP` final) foi extraído e o cabeçalho foi preenchido com `LATEST` e `DP`. Quem quiser alterar a extensão edita o `.fs`, roda `ferramentas/testes/compila_ext_camelforth_v1.01.py` (precisa dos modelos de emulador em `ferramentas/`) e carrega o `.bin` novo com `L A000`. O tamanho final não pode passar de B7FF.

**A extensão de arquivos (slot 2)** é feita do mesmo jeito, com um cabeçalho em C000 cujos `LATEST` e `DP` iniciais são os finais da extensão 1 (B6E5 e 60B6). Fonte comentado: `ext2_mutirao_v1.01.fs`; compilador: `ferramentas/testes/compila_ext2_camelforth_v1.01.py`. Ela não tem nenhuma rotina em assembly: usa `SPIX`, `SDREAD`, `SDWRITE`, `FSINIT`, `NEXTCLU`, `CLU>LBA` e as outras palavras da extensão 1. Estrutura do `SAVE`:

1. lê o nome (`NOME`), procura-o na raiz (`FINDDIR`), guardando a posição do arquivo antigo e da primeira entrada livre;
2. aloca os clusters um a um (`ALLOC1`): acha um livre (`FINDFREE`), marca fim de cadeia, liga ao anterior (`FATSET`, nas duas FATs) e grava os dados (`PUTCLU`); se faltar espaço, devolve tudo e aborta;
3. grava a entrada de diretório (`MKENT`/`PUTENT`), no lugar da antiga ou na primeira livre;
4. só então libera a cadeia antiga (`FREECHAIN`).

**Lições da construção** (úteis para quem for escrever mais palavras):
- Os desvios de 8 bits: o primeiro `PUTCLU` tinha um `IF` de 140 bytes, o salto estourou e o Forth reiniciou. Para não depender de sorte, existe o verificador estático `ferramentas/testes/verif_ext_camelforth_v1.01.py`, que decodifica cada palavra compilada e confere se todo desvio cai numa instrução da própria palavra. Rodou nas duas extensões, sem erros.
- Dados com valor inicial (`CREATE ... C,`) não vão para a EEPROM, só o código.

**Montagem do kernel.** O fonte original (formato do assembler `as31`) foi convertido com `conv_as31_para_asm51_v1.01.py` para o assembler `asm51` das ferramentas do projeto. A listagem comentada está em `Listagem_CamelForth_v1.01.md/.pdf`.

## 12. O que foi testado e o que falta

Testado no emulador (scripts em `ferramentas/testes/`; resultados em `resultado_teste_camelforth_*.txt`):

- Kernel (`teste_camelforth_kernel_v1.02.py`, resultado em `resultado_teste_camelforth_kernel_v1.03.txt`): aritmética, definições, `DO LOOP`, `RECURSE`, `CREATE DOES>`, `."`, `S"`, `WORDS`, `DUMP`, `BYE`; e o gancho de extensões sem nenhuma extensão instalada.
- Extensão da placa (`teste_camelforth_ext_v1.01.py`), repetida com o kernel v1.03: RTC (modelo DS1307: `RTCR`, `RTCW`, `.HORA`); LCD (1602 e controlador duplo); buzzer (frequência e duração medidas nas transições de P3.5: 100, 440, 1000 e 4000 Hz); SD (modelo SPI): `SDINIT`, `SDREAD`, `SDWRITE`, `FILES`, `SLOAD` em FAT16/SDHC e FAT32/SDSC.
- Extensão de arquivos (`teste_camelforth_ext2_v1.01.py`, `..._borda_v1.01.py`; resultado em `resultado_teste_camelforth_ext2_v1.01.txt`), em FAT16/SDHC (4 setores por cluster) e em FAT32/SDSC (8 setores por cluster), conferindo **depois de cada operação**, com um verificador independente, que: o conteúdo gravado é idêntico; os arquivos antigos não mudaram; as duas FATs são iguais; nenhum cluster ficou órfão ou cruzado; o número de clusters de cada arquivo está certo. Casos: 1300 bytes; 5000 bytes (vários clusters); sobrescrever com arquivo menor e maior (sem entrada duplicada, cadeia antiga liberada); arquivo vazio; `KILL`; reaproveitar o espaço liberado; `KILL` de arquivo que não existe; `SAVE` sem nome; `REC` + `SAVE` + `SLOAD` (ida e volta, executando o programa gravado). Bordas: disco cheio (`SD cheio`, sem entrada e sem cluster órfão), arquivo maior que o espaço livre (a cadeia parcial é devolvida), diretório cheio (`dir cheio`), reaproveitamento de entrada apagada, nome em minúsculas, nome sem extensão, nome longo cortado em 8.3.
- **Integração pelo monitor** (`teste_camelforth_integracao_v1.01.py`): EEPROM virgem; `L 8000` (kernel), `L A000` (extensão), `L C000` (BASIC) e, por cima dele, `L C000` (extensão de arquivos), tudo por XMODEM; reinício; `B 8000`; `SDINIT`, `SAVE`, `FILES` e `KILL` funcionando.
- O kernel v1.03 foi comparado com o v1.02: só mudam os bytes do gancho (978E–97BF) e o código novo no fim (998C–99C7); os demais 6490 bytes são idênticos.

**Não testado em hardware real** (a placa ainda não está montada): velocidade real do I2C com o LCD e o relógio, cartões SD reais (níveis de tensão 3,3 V, tempos, tempo de gravação de um setor), buzzer, a colagem de texto pela serial sem controle de fluxo, e o `REC` com um terminal de verdade (eco, CR/LF). Gravar em cartões reais merece teste com um **cartão descartável** primeiro, e com backup do que importa. Se algo se comportar diferente na placa, anote e me diga que ajusto.

## 13. Índice das palavras do kernel

Endereços no slot 0 (kernel v1.03; iguais aos do v1.02). "imediata" marca palavras que executam durante a compilação.

| Palavra | Endereço | |
|---|---|---|
| `EMIT` | 802A | |
| `KEY` | 803B | |
| `KEY?` | 8051 | |
| `EXIT` | 8066 | |
| `LIT` | 8072 | |
| `EXECUTE` | 8099 | |
| `VARIABLE` | 80AB | |
| `CONSTANT` | 80BF | |
| `USER` | 80E7 | |
| `DUP` | 811D | |
| `?DUP` | 812E | |
| `DROP` | 813D | |
| `SWAP` | 8159 | |
| `>R` | 81A0 | |
| `R>` | 81B4 | |
| `R@` | 81CF | |
| `SP@` | 81E8 | |
| `SP!` | 81FD | |
| `RP@` | 8208 | |
| `RP!` | 821E | |
| `NIP` | 8232 | |
| `TUCK` | 823D | |
| `!` | 8246 | |
| `C!` | 8255 | |
| `@` | 8260 | |
| `C@` | 826F | |
| `I!` | 827C | |
| `IC!` | 8285 | |
| `I@` | 828D | |
| `IC@` | 829F | |
| `+` | 82AC | |
| `M+` | 82BF | |
| `-` | 82DD | |
| `AND` | 82F2 | |
| `OR` | 8305 | |
| `XOR` | 8319 | |
| `INVERT` | 8330 | |
| `NEGATE` | 8341 | |
| `1+` | 834F | |
| `1-` | 8357 | |
| `><` | 8366 | |
| `2*` | 8374 | |
| `2/` | 8386 | |
| `LSHIFT` | 839E | |
| `RSHIFT` | 83C3 | |
| `+!` | 83E4 | |
| `<>` | 83F9 | |
| `0=` | 8403 | |
| `0<` | 8417 | |
| `=` | 8421 | |
| `<` | 842A | |
| `>` | 8438 | |
| `U<` | 8442 | |
| `U>` | 844C | |
| `(LOOP)` | 847C | |
| `(+LOOP)` | 849C | |
| `I` | 84D2 | |
| `J` | 84EF | |
| `UNLOOP` | 851B | |
| `UM*` | 8533 | |
| `UM/MOD` | 85AF | |
| `FILL` | 85C9 | |
| `I->D` | 85EE | |
| `D->I` | 861A | |
| `CMOVE` | 8625 | |
| `CMOVE>` | 8653 | |
| `SKIP` | 868D | |
| `SCAN` | 86C0 | |
| `N=` | 86F1 | |
| `ALIGN` | 8743 | |
| `ALIGNED` | 874F | |
| `CELL` | 8758 | |
| `CELL+` | 8765 | |
| `CELLS` | 8771 | |
| `CHAR+` | 877C | |
| `CHARS` | 8787 | |
| `>BODY` | 8791 | |
| `COMPILE,` | 87A2 | |
| `!CF` | 87B5 | |
| `,CF` | 87CE | |
| `!COLON` | 87DA | |
| `,EXIT` | 87EA | |
| `,BRANCH` | 87FD | |
| `,DEST` | 8821 | |
| `!DEST` | 8835 | |
| `,UNLOOP` | 884F | |
| `BL` | 885D | |
| `TIBSIZE` | 886D | |
| `TIB` | 8879 | |
| `U0` | 8884 | |
| `>IN` | 8890 | |
| `BASE` | 889D | |
| `STATE` | 88AB | |
| `DP` | 88B6 | |
| `LATEST` | 88D5 | |
| `HP` | 88E0 | |
| `LP` | 88EB | |
| `IDP` | 88F7 | |
| `S0` | 8902 | |
| `PAD` | 890E | |
| `L0` | 8919 | |
| `R0` | 8924 | |
| `UINIT` | 8932 | |
| `#INIT` | 8954 | |
| `S>D` | 8960 | |
| `?NEGATE` | 8971 | |
| `ABS` | 8984 | |
| `DNEGATE` | 8994 | |
| `?DNEGATE` | 89B4 | |
| `DABS` | 89C7 | |
| `M*` | 89D2 | |
| `SM/REM` | 89F6 | |
| `FM/MOD` | 8A2B | |
| `*` | 8A82 | |
| `/MOD` | 8A8F | |
| `/` | 8A9E | |
| `MOD` | 8AAA | |
| `*/MOD` | 8AB8 | |
| `*/` | 8AC8 | |
| `MAX` | 8AD4 | |
| `MIN` | 8AEB | |
| `2@` | 8B01 | |
| `2!` | 8B16 | |
| `2DROP` | 8B2E | |
| `2DUP` | 8B3C | |
| `2SWAP` | 8B4B | |
| `2OVER` | 8B61 | |
| `COUNT` | 8B7A | |
| `CR` | 8B8C | |
| `SPACE` | 8BA5 | |
| `SPACES` | 8BB5 | |
| `UMIN` | 8BCF | |
| `UMAX` | 8BE7 | |
| `ACCEPT` | 8C01 | |
| `TYPE` | 8C6D | |
| `(IS',0x22,')` | 8CA1 | |
| `(S',0x22,')` | 8CB7 | |
| `ICOUNT` | 8D40 | |
| `ITYPE` | 8D55 | |
| `IWORD` | 8D89 | |
| `UD/MOD` | 8DA7 | |
| `UD*` | 8DCB | |
| `HOLD` | 8DEE | |
| `<#` | 8E06 | |
| `>DIGIT` | 8E17 | |
| `#` | 8E3A | |
| `#>` | 8E64 | |
| `SIGN` | 8E7B | |
| `U.` | 8E91 | |
| `.` | 8EA5 | |
| `DECIMAL` | 8ECA | |
| `HEX` | 8EDB | |
| `HERE` | 8EED | |
| `ALLOT` | 8EFB | |
| `,` | 8F05 | |
| `C,` | 8F17 | |
| `IHERE` | 8F2D | |
| `IALLOT` | 8F3C | |
| `I,` | 8F47 | |
| `IC,` | 8F5A | |
| `SOURCE` | 8F70 | |
| `/STRING` | 8F7F | |
| `>COUNTED` | 8F9D | |
| `WORD` | 8FB3 | |
| `NFA>LFA` | 901D | |
| `NFA>CFA` | 9030 | |
| `IMMED?` | 9048 | |
| `FIND` | 9056 | |
| `LITERAL` | 90AD | imediata |
| `DIGIT?` | 90CE | |
| `?SIGN` | 9117 | |
| `>NUMBER` | 915B | |
| `?NUMBER` | 91D4 | |
| `INTERPRET` | 91F8 | |
| `EVALUATE` | 9274 | |
| `QUIT` | 92A8 | |
| `ABORT` | 92F8 | |
| `?ABORT` | 930A | |
| `CHAR` | 934F | |
| `[CHAR]` | 9365 | imediata |
| `(` | 9377 | imediata |
| `\\` | 9388 | imediata |
| `CREATE` | 939D | |
| `(DOES>)` | 93DF | |
| `DOES>` | 93F6 | imediata |
| `RECURSE` | 9411 | imediata |
| `[` | 9421 | imediata |
| `]` | 9431 | |
| `HIDE` | 9444 | |
| `REVEAL` | 9468 | |
| `IMMEDIATE` | 948F | |
| `:` | 94A5 | |
| `;` | 94B3 | imediata |
| `['']` | 94C1 | imediata |
| `POSTPONE` | 94DA | imediata |
| `IF` | 9518 | imediata |
| `THEN` | 9531 | imediata |
| `ELSE` | 9542 | imediata |
| `BEGIN` | 9561 | imediata |
| `UNTIL` | 956D | imediata |
| `AGAIN` | 9581 | imediata |
| `WHILE` | 9595 | imediata |
| `REPEAT` | 95A4 | imediata |
| `>L` | 95AE | |
| `L>` | 95C6 | |
| `DO` | 95E1 | imediata |
| `ENDLOOP` | 95FE | |
| `LOOP` | 961E | imediata |
| `+LOOP` | 962E | imediata |
| `LEAVE` | 963E | imediata |
| `WITHIN` | 9663 | |
| `MOVE` | 967D | |
| `DEPTH` | 96AF | |
| `ENVIRONMENT?` | 96CE | |
| `WORDS` | 96E0 | |
| `.S` | 9714 | |
| `COLD` | 9752 | |
| `DUMP` | 9831 | |
| `!P1` | 988D | |
| `@P1` | 989A | |
| `!TCON` | 98AD | |
| `@TCON` | 98BC | |
| `SWITCH` | 98D0 | |
| `INITTASK` | 990A | |
| `CLOCKON` | 9962 | |
| `CLOCKOFF` | 997D | |
| `BYE` | 9989 | |

(As palavras das extensões aparecem em `WORDS` depois das do kernel; as da extensão de arquivos estão na seção 14.)


## 14. Índice das palavras da extensão de arquivos (slot 2)

Endereços no slot 2 (extensão de arquivos v1.01). As três primeiras são as que você usa; as outras são auxiliares (aparecem em `WORDS`).

| Palavra | Endereço | |
|---|---|---|
| `SAVE` | CB88 | **para o usuário** |
| `KILL` | CB5B | **para o usuário** |
| `REC` | CD4E | **para o usuário** |
| `LIMIT` | C012 | |
| `FATSZ` | C020 | |
| `CURL` | C02D | |
| `DLBA` | C03A | |
| `FRLBA` | C048 | |
| `OCLU` | C055 | |
| `FC` | C060 | |
| `FLB` | C06C | |
| `SLB` | C078 | |
| `SVAL` | C085 | |
| `FIRST` | C093 | |
| `PCL` | C09F | |
| `NXT` | C0AB | |
| `NFATS` | C0B9 | |
| `ESZ` | C0C5 | |
| `DOFF` | C0D2 | |
| `FROFF` | C0E0 | |
| `HAVEF` | C0EE | |
| `DSTP` | C0FB | |
| `FOF` | C107 | |
| `FND` | C113 | |
| `PTR` | C11F | |
| `REMN` | C12C | |
| `FSZ` | C138 | |
| `RP` | C143 | |
| `D2/` | C14F | |
| `DU<` | C186 | |
| `FSINIT2` | C19E | |
| `CLUSEC` | C27C | |
| `FATPUT` | C309 | |
| `FATSET` | C36B | |
| `FREE?` | C3CD | |
| `SCANGO` | C415 | |
| `SCAN1` | C44B | |
| `FINDFREE` | C498 | |
| `EOCV` | C512 | |
| `FREECHAIN` | C53C | |
| `PUTLAST` | C596 | |
| `PUTFULL` | C5DB | |
| `PUTSEC` | C60B | |
| `PUTCLU` | C655 | |
| `LINK1` | C681 | |
| `ALLOC1` | C6BD | |
| `ALLOCFILE` | C758 | |
| `DENT2` | C7A2 | |
| `DSEC2` | C8C7 | |
| `DIRWALK2` | C917 | |
| `FINDDIR` | C9E6 | |
| `NOME` | CA0B | |
| `MKENT` | CA38 | |
| `PUTENT` | CB02 | |
| `KILLENT` | CB23 | |
| `NOLF` | CC15 | |
| `ISSTOP` | CC56 | |
| `RECLINE` | CCD7 | |

LATEST = CD4A (`REC`), `DP` final = 6102.

---

*CamelForth © 1994, 1995, 1999 Bradford J. Rodriguez, licença GPL v3 (arquivo `LICENSE_GPLv3.txt`). Porte para a Placa Mutirão e extensão: Tabajara Labs.*
