# Placa de expansão RAM/ROM — tradução do ReadMe original

> Tradução de `projeto original/Expansion PCB/ReadMe`.

Esta é a placa opcional de RAM/ROM para o computador 8031. Contém 2 EPROMs e um chip de SRAM e pode ser usada para expandir o computador como você quiser, mas foi projetada para rodar o CamelForth 1.x para a CPU 8051.

Os endereços das ROMs e da RAM podem ser mudados com os jumpers ao lado deles. Cuide para não colocar o mesmo jumper em chips diferentes. A RAM fica ao mesmo tempo nos espaços de ROM e de RAM, por projeto, pois o CamelForth exige isso.

- 2000H–3FFFH — ExtBASIC (comandos estendidos do BASIC)
- A000H–BFFFH — CamelForth 1.6
- E000H–FFFFH — SRAM nos espaços de RAM e de ROM

Como projetada, a ROM da esquerda fica em 2000H e contém código que estende o conjunto de comandos do BASIC-52 com o comando CAMEL (maiúsculas ou minúsculas) para iniciar o CamelForth. A ROM central fica em A000H e contém o CamelForth 1.6. Mude a diretiva `.org` e recompile para mudar os endereços. O código-fonte está em http://www.camelforth.com/page.php?4. A RAM fica em E000H, como o CamelForth exige. Essa faixa pode ser mudada no código-fonte e recompilada, mas a RAM deve continuar nos dois espaços, o que se consegue fazendo um AND dos sinais /PSEN e /RD para o chip de RAM.

O BASIC-52 não "enxerga" a RAM em E000h, pois ela não é contígua aos 32K de SRAM da placa principal, mas dá para acessá-la com o comando XBY para gravar código de máquina nessa faixa e depois usar CALL para executá-lo a partir do BASIC-52.

A documentação do BASIC-52 explica como adicionar comandos novos e remapear/renomear os existentes. Uma ressalva: não pode haver colisão de nomes. Por isso "camel" inicia o CamelForth e não "forth", que conflitaria com o comando FOR do BASIC. Veja `ExtBASIC.ASM` e a documentação do BASIC-52 da Intel para saber como foi feito nesta placa. Exige endereços de memória muito específicos, por isso ficou numa EPROM separada.

**NOTA:** a ROM que estende os comandos do BASIC deve ser uma SGS M2764A ou ST M2764A. A 27C64A da SGS/ST não funciona. O autor não achou outra EPROM que sirva e ainda não investigou o motivo com um analisador lógico.

============

Etiquetas Avery foram usadas para cobrir e proteger as EPROMs; os arquivos são fornecidos para facilitar a impressão. Os arquivos .obj são arquivos .hex para gravar as ROMs. Cuide para que o gravador os carregue nos endereços base do buffer e não na parte alta, onde foram compilados. No software MaxLoader do gravador TopMax, o autor precisou copiar o buffer de 2000–3FFF para 0, para gravar o ExtBASIC numa EPROM no endereço base. O arquivo .bin fornecido é mais fácil de gravar. O .obj do CamelForth precisa ser convertido em .bin se o gravador não lidar com .hex. Existem conversores online e utilitários antigos que rodam no DOSBox.

============

Depois do VCFSW 2024, os Gerbers e o esquema inicial desenhado à mão desta expansão foram colocados na pasta `Expansion PCB/Gerbers/`.

## Gerbers da placa de expansão (tradução do Readme da pasta Gerbers)

Estes são os gerbers da placa de expansão. O autor usou a JLCPCB e não teve nenhum problema com as placas ao recebê-las.
