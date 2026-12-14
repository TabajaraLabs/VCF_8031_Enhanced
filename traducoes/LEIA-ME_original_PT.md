# Computador Kit 8031 para o VCF Southwest — tradução do README original

> Tradução para o português do README do projeto original de Raymond Jett (Arcadecomponents). O texto em inglês está em `projeto original/README.md`.

Bem-vindo à montagem do computador 8031 do VCFSW!

Esta placa foi projetada para o evento com alguns objetivos em mente:

- Usar uma CPU antiga e peças fáceis de encontrar
- Peças reaproveitáveis
- Fácil de montar: sem componentes SMD
- Requisitos de alimentação flexíveis
- Fácil de programar
- Fácil de interfacear
- Expansível

A maioria desses requisitos foi fácil de atender. A placa usa uma simples fonte de parede de 8 a 12 V CC, 1 A, com conector barrel de centro positivo, mas há um conector SMD opcional para quem preferir usar outra entrada de +5 V CC regulados. Usar BASIC facilitou a vida de programadores iniciantes, sem exigir conhecimento de assembly ou código de máquina.

Esses processadores e a maior parte das peças são fáceis de reaproveitar de outras placas. Um projeto retrô ou homebrew não precisa ser caro! A placa funciona com CPUs 8031, 8032, 8051 ou 8052, pois aterra o pino que faria as CPUs 805x ignorarem a ROM interna, e inicia o BASIC-52 1.2a a partir da EPROM. Os kits podem ser obtidos no site da Arcadecomponents e, para quem quiser fazer o seu próprio, os gerbers estão neste repositório para encomendar as placas na sua fábrica preferida. Para quem está na Europa, a [loja Heinpragt.nl](https://www.heinpragt.nl/?product=nmc27c64q-150-eprom-8031-kit-computer-for-vcf-southwest) vende ROMs pré-programadas e outros CIs para ajudar a montar o kit sem o frete caro e as taxas dos EUA.

Os pinos não usados do microcontrolador foram levados a um conector de 20 pinos, chamado CN1, para facilitar expansões. Os pinos fazem entrada e saída, então o uso só é limitado pela sua imaginação. Latches podem manter saídas em nível fixo, transistores podem acionar cargas maiores como relés, e optoacopladores podem interfacear com segurança com o mundo externo.

A interface de expansão, chamada CN2, usa um conector de 40 pinos e permite ligar circuitos adicionais aos barramentos de endereço e de dados. Inclui sinais de controle e seleções de chip decodificadas em limites de 8 K para simplificar a interface com o microcontrolador.

O computador roda o BASIC-52 versão 1.2a, modificado por Dan Karmann para rodar no 8051 em vez da arquitetura 8052, que tem pequenas diferenças como um temporizador a menos. A arquitetura 803x/805x é diferente do que você provavelmente conhece: tem 64 K de espaço de endereçamento, mas com espaços separados de 64 K para RAM e ROM. Esse código não é do autor, então não está neste repositório, mas é fácil de achar na internet como arquivo .hex. Se o seu gravador de EPROM não aceitar arquivos .hex, será preciso um utilitário para converter o arquivo em binário. Esses programas podem exigir o DOSBox no seu PC com Windows.

---------

Mapa de memória ROM do computador:

0000–1FFFh — BASIC-52 1.2 ou 1.2a

Mapa de memória RAM do computador:

0000–007Fh — RAM interna (CPU 803x)
0080–7FFFh — RAM externa 32K x 8
ou
0000–00FFh — RAM interna (CPU 805x)
0100–7FFFh — RAM externa 32K x 8

---------

Módulo opcional CamelForth 1.6: apresentado no VCF Southwest 2024 (14 a 16 de junho de 2024), disponível aqui depois do evento.

O CamelForth é distribuído sob a Licença Pública Geral GNU e pode ser encontrado em: http://www.camelforth.com/page.php?4

Mapa de memória da ROM do módulo:

2000–3FFFh — Extensões do BASIC-52 que adicionam a palavra-chave "camel" para iniciar o CamelForth

A000–BFFFh — CamelForth 1.6

Mapa da RAM compartilhada do computador (fica ao mesmo tempo no espaço de RAM e no de ROM; isso é exigido pelo software CamelForth, que não usa a RAM de 0000–7FFFh):

E000–EFFFh — RAM de código

F000–FDFFh — RAM de dados

FE00–FFFFh — RAM UPHI

---------

Alguns programas úteis que o autor encontrou durante o projeto:

1. **A51 Assembler**: assembler de 8051 que roda em MS-DOS, baixado de http://www.camelforth.com/page.php?4. Ao mudar o endereço inicial do código de 0000 para 2000h nos testes, a diretiva `.org 0` precisou ser escrita como `.org 8192`, `.org h'2000` ou `.org 0x2000` para gerar os endereços corretos. Se escrever `.org 2000`, o código começará em 07D0h, que é 2000 em decimal! O autor tropeçou nisso e obteve a resposta de um gentil usuário do Reddit. :) A saída do assembler é em formato .hex. Se o seu gravador não aceitar arquivos hex, existem utilitários na web para converter hex em bin.

2. **Tutor51**: programa residente (TSR) chamado com Alt – Shift esquerdo – T, que mostra dicas de programação para o 8051. Veio num antigo CD de shareware de ferramentas de programação.

Nenhum dos dois roda nativamente no Windows 7, 8 ou 10, mas ambos rodam dentro do DOSBox.

---------

Problemas, bugs e esquisitices:

O gravador TopMax do autor reconheceu o formato .hex e carregou os dados corretamente para gravar uma EPROM, mas colocou o código nos endereços em que foi montado no buffer. Assim, o .hex do CamelForth foi parar no buffer a partir de A000, e foi preciso copiar o código de A000–BFFF para 0000h antes de gravar as EPROMs. O resultado pode variar conforme o gravador.

O autor teve problemas de temporização com EPROMs AM2764A-1: elas não eram "vistas" pelo 8031. Trocar por outra EPROM resolveu.
