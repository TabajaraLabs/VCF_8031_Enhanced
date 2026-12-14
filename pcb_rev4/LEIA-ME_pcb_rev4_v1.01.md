# PCB rev4 (v1.01) - Placa Mutirão 8031 - EM REVISÃO, NÃO FABRICAR

Gerado por script (gerador_pcb_rev4_v1.01.py) porque não existe projeto-fonte editável da rev3 (só PDFs e gerbers).

## O que tem
- Placa SEM TRILHAS (só footprints, redes e ratsnest): precisa ser roteada no KiCad (autoroute ou manual). Posições dos furos copiadas dos gerbers rev3.
- Rede (netlist) tirada do esquema em PDF + modificação embutida: AT89S52 (EA=+5V), X28C256 no soquete U4 (A13, A14, /WE ligados; /CE = U5 pino 6 = /A15; /OE = saída da U5 pino 11), U5 portas 2 (inversor de A15), 3 e 4 (OE) reconectadas. Sem fios e sem pinos dobrados.
- Novos opcionais: JP1 I2C (GND +5V SDA=I/O0 SCL=I/O1), JP2 SD (GND +5V SCK=I/O2 MOSI=I/O3 MISO=I/O4 CS=I/OINT), buzzer em P3.5 (BZ1, Q1 BC547, R3 1k, D3 1N4148).
- Todos os textos em português; rótulos dos sinais de CN1 e CN2 em cada pino (pares acima, ímpares abaixo).

## Espaço para rótulos
Na rev3 só há ~2,4 mm acima das fileiras superiores de CN1/CN2; não cabem nomes. Na rev4 a borda superior foi para y=77 mm (placa mais alta 6 mm).

## Pendências / atenção
- Sem trilhas; sem plano/pour de GND; footprints genéricos (confirmar dimensões e polaridades de C10-C13, D1, D2, SW1, CN4).
- Conector USB (CN5) NÃO incluído (só jack CN4): a rev3 usava micro-USB SMD.
- Pinagem de CN1 (pinos pares: 2,4=+5V; 6 livre; 8-18=GND; 20=T1) lida do esquema; conferir na placa.
- Esquema (.kicad_sch) NÃO foi gerado: a netlist está em netlist_rev4_v1.01.csv.
- Gate U5-1 (1Y, pino 3) fica sem uso.
