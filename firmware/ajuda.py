# -*- coding: utf-8 -*-
# Gera o arquivo AJUDA para gravar em B800 com  L B800
R={
'A':"A end: monta assembler no end, uma linha por vez (MOV A,#5). Linha vazia ou . sai.",
'B':"B [end]: inicia programa; sem end, o slot padrao. Ex: B C000",
'C':"C ini fim: CRC-16 da faixa (igual ao do XMODEM). Ex: C C000 DFFF",
'D':"D [ini [fim]]: mostra memoria em hexa e ASCII. Ex: D 2000 20FF",
'E':"E end [b..]: grava bytes. Sem bytes: interativo (Enter pula, . sai). Ex: E 2000 12 34",
'F':"F ini fim b: preenche a faixa com o byte b. Ex: F 2000 20FF 00",
'G':"G [end]: executa em end (RET volta). Sem end: continua o depurador.",
'H':"H ini fim b..: procura bytes (ate 8). Ex: H 8000 FFFF 02 C0",
'I':"I: recebe arquivo Intel HEX como texto. ESC cancela.",
'J':"J: lista slots. J n: slot n e o padrao. J n nome: nomeia. Ex: J 2 BASIC",
'K':"K a b n: compara n bytes de a com b. Ex: K 2000 3000 100",
'L':"L end: recebe XMODEM-CRC (nao 1K) e grava em end (EEPROM se >=8000). Ex: L C000",
'M':"M orig dest n: copia n bytes de orig para dest. Ex: M 2000 3000 100",
'N':"N [n]: executa n instrucoes (1) e mostra registradores.",
'O':"O [end]: ponto de parada unico na RAM 2000-7FFF; G corre ate ele. Sem end: cancela.",
'P':"P: estado. P end: protege o slot de end. P end 0: libera. P FF80 0: libera o catalogo ate o reset.",
'Q':"Q: teste de RAM (APAGA TUDO), uns 6 s.",
'R':"R [pc]: registradores e proxima instrucao; com pc, define o PC.",
'S':"S X|C|I: espaco de D E F M K H: X dados, C codigo, I RAM interna.",
'T':"T: tabela dos 4 slots (8000 A000 C000 E000) e se estao ocupados.",
'U':"U [end [n]]: desmonta n instrucoes (12). Ex: U C000 10",
'V':"V [n end]: vetores de interrupcao (0 INT0 1 T0 2 INT1 3 T1 4 serie 5 T2).",
'W':"W orig dest n: copia RAM para EEPROM e confere. Ex: W 2000 A000 1000",
'X':"X ini fim: envia a faixa por XMODEM-CRC. Ex: X C000 DFFF",
'Y':"Y n: baud 1=1200 2=2400 3=4800 4=9600 5=19200 6=28800 7=57600. Reset volta a 9600.",
'Z':"Z: autoteste da placa (RAM, execucao na RAM, EEPROM).",
'@':"@: mostra data e hora. @ hhmm: acerta hora. @ hhmm ddmm aa: hora e data.",
}
out=b''
for k in sorted(R):
    t=R[k].encode('ascii'); out+=k.encode()+t+b'\0'
print(len(out),'bytes de 2048')
assert len(out)<=2048
out+=b'\xff'*(2048-len(out))
open('ajuda_mutirao_v1.01.bin','wb').write(out)
open('ajuda_mutirao_v1.01.txt','w').write('\n'.join(k+'  '+R[k] for k in sorted(R))+'\n')
