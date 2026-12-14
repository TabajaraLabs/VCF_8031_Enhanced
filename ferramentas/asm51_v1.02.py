#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
asm51.py - montador MCS-51 em Python (subconjunto compativel com ASEM-51).
Tabajara Labs - Placa Mutirao Homebrew.

Uso:  asm51.py fonte.a51 [-o saida.hex] [-b saida.bin] [-l listagem.lst] [--org-base N]
Segmentos: CSEG (padrao), XSEG (RAM externa, so simbolos), DSEG/ISEG (simbolos).
Diretivas: ORG EQU BIT DATA IDATA XDATA CODE SET DB DW DS END CSEG XSEG DSEG ISEG
"""
import re, sys, argparse

SFR = {
 'P0':0x80,'SP':0x81,'DPL':0x82,'DPH':0x83,'PCON':0x87,'TCON':0x88,'TMOD':0x89,
 'TL0':0x8A,'TL1':0x8B,'TH0':0x8C,'TH1':0x8D,'P1':0x90,'SCON':0x98,'SBUF':0x99,
 'P2':0xA0,'IE':0xA8,'P3':0xB0,'IP':0xB8,'T2CON':0xC8,'T2MOD':0xC9,'RCAP2L':0xCA,
 'RCAP2H':0xCB,'TL2':0xCC,'TH2':0xCD,'PSW':0xD0,'ACC':0xE0,'B':0xF0,'WDTRST':0xA6,
 'AUXR':0x8E,'AUXR1':0xA2,
}
BITS = {  # bits com nome proprio
 'IT0':0x88,'IE0':0x89,'IT1':0x8A,'IE1':0x8B,'TR0':0x8C,'TF0':0x8D,'TR1':0x8E,'TF1':0x8F,
 'RI':0x98,'TI':0x99,'RB8':0x9A,'TB8':0x9B,'REN':0x9C,'SM2':0x9D,'SM1':0x9E,'SM0':0x9F,
 'EX0':0xA8,'ET0':0xA9,'EX1':0xAA,'ET1':0xAB,'ES':0xAC,'ET2':0xAD,'EA':0xAF,
 'PX0':0xB8,'PT0':0xB9,'PX1':0xBA,'PT1':0xBB,'PS':0xBC,'PT2':0xBD,
 'CP_RL2':0xC8,'C_T2':0xC9,'TR2':0xCA,'EXEN2':0xCB,'TCLK':0xCC,'RCLK':0xCD,'EXF2':0xCE,'TF2':0xCF,
 'P':0xD0,'OV':0xD2,'RS0':0xD3,'RS1':0xD4,'F0':0xD5,'AC':0xD6,'CY':0xD7,
 'RXD':0xB0,'TXD':0xB1,'INT0':0xB2,'INT1':0xB3,'T0':0xB4,'T1':0xB5,'WR':0xB6,'RD':0xB7,
}
DIRECTIVES = {'ORG','EQU','BIT','DATA','IDATA','XDATA','CODE','SET','DB','DW','DS','END',
              'CSEG','XSEG','DSEG','ISEG','BSEG','DBIT'}

class AsmError(Exception): pass

# ---------------------------------------------------------------- expressoes
TOK = re.compile(r"\s*(?:(0[xX][0-9A-Fa-f]+)|([0-9][0-9A-Fa-f]*[HhBbDdOoQq]?)|('(?:[^']|'')*')|(\$)|([A-Za-z_?@][\w?@]*)|(<<|>>|<=|>=|<>|[-+*/()<>=.,#]))")

def tokenize(s):
    pos = 0; out = []
    s = s.rstrip()
    while pos < len(s):
        m = TOK.match(s, pos)
        if not m: raise AsmError("sintaxe invalida em: %r" % s[pos:])
        pos = m.end()
        if m.group(1): out.append(('num', int(m.group(1), 16)))
        elif m.group(2):
            t = m.group(2).upper()
            out.append(('num', parse_num(t)))
        elif m.group(3):
            body = m.group(3)[1:-1].replace("''", "'")
            out.append(('str', body))
        elif m.group(4): out.append(('dollar', '$'))
        elif m.group(5): out.append(('id', m.group(5).upper()))
        else: out.append(('op', m.group(6)))
    return out

def parse_num(t):
    if re.fullmatch(r'[0-9A-F]+H', t): return int(t[:-1], 16)
    if re.fullmatch(r'[01]+B', t): return int(t[:-1], 2)
    if re.fullmatch(r'[0-7]+[OQ]', t): return int(t[:-1], 8)
    if re.fullmatch(r'[0-9]+D?', t): return int(t.rstrip('D'))
    raise AsmError("numero invalido: " + t)

class Expr:
    """avaliador de expressoes com precedencia estilo ASEM-51"""
    def __init__(self, asm, toks, pc):
        self.a = asm; self.t = toks; self.i = 0; self.pc = pc
    def peek(self):
        return self.t[self.i] if self.i < len(self.t) else (None, None)
    def take(self):
        v = self.peek(); self.i += 1; return v
    def parse(self):
        v = self.p_or()
        return v
    def p_or(self):
        v = self.p_and()
        while self.peek() in (('id','OR'), ('id','XOR')):
            op = self.take()[1]; r = self.p_and()
            v = (v | r) if op == 'OR' else (v ^ r)
        return v
    def p_and(self):
        v = self.p_not()
        while self.peek() == ('id','AND'):
            self.take(); v &= self.p_not()
        return v
    def p_not(self):
        if self.peek() == ('id','NOT'):
            self.take(); return (~self.p_not()) & 0xFFFF
        return self.p_rel()
    def p_rel(self):
        v = self.p_add()
        while True:
            k, x = self.peek()
            if (k == 'op' and x in ('=','<','>','<=','>=','<>')) or (k == 'id' and x in ('EQ','NE','LT','LE','GT','GE')):
                self.take(); r = self.p_add()
                x = {'=':'EQ','<>':'NE','<':'LT','>':'GT','<=':'LE','>=':'GE'}.get(x, x)
                v = int({'EQ':v==r,'NE':v!=r,'LT':v<r,'GT':v>r,'LE':v<=r,'GE':v>=r}[x]) * 0xFFFF
            else: return v
    def p_add(self):
        v = self.p_mul()
        while self.peek() in (('op','+'), ('op','-')):
            op = self.take()[1]; r = self.p_mul()
            v = v + r if op == '+' else v - r
        return v
    def p_mul(self):
        v = self.p_un()
        while True:
            k, x = self.peek()
            if (k == 'op' and x in ('*','/','<<','>>')) or (k == 'id' and x in ('MOD','SHL','SHR')):
                self.take(); r = self.p_un()
                if x == '*': v *= r
                elif x == '/': v = int(v / r) if r else 0
                elif x in ('MOD',): v = v % r if r else 0
                elif x in ('SHL','<<'): v <<= r
                else: v >>= r
            else: return v
    def p_un(self):
        k, x = self.peek()
        if k == 'op' and x == '-': self.take(); return -self.p_un()
        if k == 'op' and x == '+': self.take(); return self.p_un()
        if k == 'id' and x == 'HIGH': self.take(); return (self.p_un() >> 8) & 0xFF
        if k == 'id' and x == 'LOW': self.take(); return self.p_un() & 0xFF
        return self.p_prim()
    def p_prim(self):
        k, x = self.take()
        if k == 'num': return self.postfix(x) if self.peek() == ('op','.') else x
        if k == 'str':
            if len(x) == 1: return ord(x)
            if len(x) == 2: return (ord(x[0]) << 8) | ord(x[1])
            raise AsmError("constante de texto muito longa")
        if k == 'dollar': return self.pc
        if k == 'op' and x == '(':
            v = self.p_or()
            if self.take() != ('op', ')'): raise AsmError("falta ')'")
            return v
        if k == 'id':
            return self.postfix(self.a.sym(x))
        raise AsmError("expressao invalida perto de %r" % (x,))
    def postfix(self, base):
        while self.peek() == ('op', '.'):
            self.take(); k, x = self.take()
            bit = x if k == 'num' else self.a.sym(x) if k == 'id' else None
            if bit is None or not (0 <= bit <= 7): raise AsmError("indice de bit invalido")
            if 0x20 <= base <= 0x2F: base = (base - 0x20) * 8 + bit
            elif base >= 0x80 and base % 8 == 0: base = base + bit
            else: raise AsmError("byte nao enderecavel por bit: %02X" % base)
        return base

def split_args(s):
    """separa operandos por virgula, respeitando aspas e parenteses"""
    out = []; cur = ''; q = False; d = 0
    for ch in s:
        if ch == "'": q = not q
        if not q:
            if ch == '(': d += 1
            if ch == ')': d -= 1
            if ch == ',' and d == 0:
                out.append(cur.strip()); cur = ''; continue
        cur += ch
    if cur.strip() or out: out.append(cur.strip())
    return out

def strip_comment(l):
    q = False
    for i, ch in enumerate(l):
        if ch == "'": q = not q
        elif ch == ';' and not q: return l[:i]
    return l

# ---------------------------------------------------------------- montador
class Stmt:
    __slots__ = ('line','no','seg','addr','kind','mn','args','size','label','data')

class Asm:
    def __init__(self):
        self.syms = {}      # nome -> (valor, tipo)
        self.pending = {}   # equs tardios
        self.undefined = set()
        self.errors = []
        self.stmts = []
        self.grow = {}      # indice -> tamanho minimo para JMP/CALL

    # ---- simbolos
    def sym(self, name):
        if name in self.syms: return self.syms[name][0]
        if name in SFR: return SFR[name]
        if name in BITS: return BITS[name]
        self.undefined.add(name)
        return 0

    def ev(self, text, pc, toks=None):
        toks = toks if toks is not None else tokenize(text)
        e = Expr(self, toks, pc)
        v = e.parse()
        if e.i != len(toks): raise AsmError("lixo apos expressao: %r" % (toks[e.i:],))
        return v

    # ---- leitura
    def load(self, path):
        txt = open(path, encoding='latin-1').read().replace('\r\n', '\n').replace('\r', '\n')
        for no, raw in enumerate(txt.split('\n'), 1):
            l = strip_comment(raw).replace('\t', ' ').rstrip()
            if not l.strip(): continue
            s = Stmt(); s.line = raw; s.no = no; s.label = None
            body = l
            m = re.match(r'^\s*([A-Za-z_?@][\w?@]*)\s*:(.*)$', body)
            if m:
                s.label = m.group(1).upper(); body = m.group(2)
            else:
                m = re.match(r'^\s*([A-Za-z_?@][\w?@]*)\s+(EQU|BIT|DATA|IDATA|XDATA|CODE|SET|DBIT)\b(.*)$', body, re.I)
                if m:
                    s.kind = 'def'; s.mn = m.group(2).upper(); s.args = [m.group(3).strip()]; s.label = m.group(1).upper()
                    self.stmts.append(s); continue
                m = re.match(r'^\s*([A-Za-z_?@][\w?@]*)\s+(DB|DW|DS)\b(.*)$', body, re.I)
                if m:
                    s.label = m.group(1).upper(); body = ' ' + m.group(2) + ' ' + m.group(3)
            body = body.strip()
            if not body:
                s.kind = 'label'; s.mn = ''; s.args = []
                self.stmts.append(s); continue
            parts = body.split(None, 1)
            mn = parts[0].upper(); rest = parts[1] if len(parts) > 1 else ''
            if mn in ('EQU','BIT','DATA','IDATA','XDATA','CODE','SET') and s.label is None:
                raise AsmError("linha %d: definicao sem nome" % no)
            if s.label and len(parts) > 1 and parts[1].split(None,1)[0].upper() in ('EQU','BIT','DATA','IDATA','XDATA','CODE','SET') and False:
                pass
            s.kind = 'dir' if mn in DIRECTIVES else 'ins'
            s.mn = mn
            s.args = split_args(rest) if mn not in ('DB',) else split_args(rest)
            self.stmts.append(s)
            if mn == 'END': break

    # ---- classificacao de operandos
    REG = re.compile(r'^R([0-7])$')
    def classify(self, a, pc):
        u = a.strip()
        U = u.upper()
        if U == 'A': return ('A', 0)
        if U == 'C': return ('C', 0)
        if U == 'AB': return ('AB', 0)
        if U == 'DPTR': return ('DPTR', 0)
        m = self.REG.match(U)
        if m: return ('R', int(m.group(1)))
        if U in ('@R0', '@R1'): return ('@R', int(U[2]))
        if U == '@DPTR': return ('@DPTR', 0)
        if re.sub(r'\s+', '', U) == '@A+DPTR': return ('@A+DPTR', 0)
        if re.sub(r'\s+', '', U) == '@A+PC': return ('@A+PC', 0)
        if U.startswith('#'): return ('imm', self.ev(u[1:], pc))
        if U.startswith('/'): return ('/bit', self.bitaddr(u[1:].strip(), pc))
        return ('x', u)   # direto ou bit; decidido pela instrucao

    def bitaddr(self, text, pc):
        return self.ev(text.strip(), pc) & 0xFF

    def direct(self, text, pc):
        u = text.strip().upper()
        if u in SFR: return SFR[u]
        return self.ev(text, pc)

    # ---- tamanho/codificacao
    def encode(self, s, pc, final):
        mn = s.mn; ar = s.args
        n = len(ar)
        def need(k):
            if n != k: raise AsmError("%s requer %d operando(s)" % (mn, k))
        def rel(target, nextpc):
            d = target - nextpc
            if final and not (-128 <= d <= 127):
                raise AsmError("salto relativo fora de alcance (%d)" % d)
            return d & 0xFF
        def byte(v, what='valor'):
            if final and not (-128 <= v <= 255): raise AsmError("%s fora de 8 bits: %d" % (what, v))
            return v & 0xFF
        implied = {'NOP':0x00,'RET':0x22,'RETI':0x32}
        if mn in implied: need(0); return bytes([implied[mn]])
        if mn in ('RR','RRC','RL','RLC','SWAP','DA'):
            need(1); assert self.classify(ar[0], pc)[0] == 'A'
            return bytes([{'RR':0x03,'RRC':0x13,'RL':0x23,'RLC':0x33,'SWAP':0xC4,'DA':0xD4}[mn]])
        if mn == 'MUL': need(1); return bytes([0xA4])
        if mn == 'DIV': need(1); return bytes([0x84])
        if mn in ('AJMP','ACALL'):
            need(1); t = self.ev(ar[0], pc) & 0xFFFF
            nxt = pc + 2
            if final and (t & 0xF800) != (nxt & 0xF800):
                raise AsmError("%s fora da pagina de 2K (de %04X para %04X)" % (mn, pc, t))
            base = 0x01 if mn == 'AJMP' else 0x11
            return bytes([((t >> 8) & 7) << 5 | base, t & 0xFF])
        if mn in ('LJMP','LCALL'):
            need(1); t = self.ev(ar[0], pc) & 0xFFFF
            return bytes([0x02 if mn == 'LJMP' else 0x12, t >> 8, t & 0xFF])
        if mn == 'SJMP':
            need(1); t = self.ev(ar[0], pc); return bytes([0x80, rel(t, pc + 2)])
        if mn == 'JMP':
            need(1)
            if re.sub(r'\s+','',ar[0].upper()) == '@A+DPTR': return bytes([0x73])
            return self._jmp_call(s, pc, final, False)
        if mn == 'CALL':
            need(1); return self._jmp_call(s, pc, final, True)
        if mn in ('JC','JNC','JZ','JNZ'):
            need(1); t = self.ev(ar[0], pc)
            return bytes([{'JC':0x40,'JNC':0x50,'JZ':0x60,'JNZ':0x70}[mn], rel(t, pc + 2)])
        if mn in ('JB','JNB','JBC'):
            need(2); b = self.bitaddr(ar[0], pc); t = self.ev(ar[1], pc)
            return bytes([{'JB':0x20,'JNB':0x30,'JBC':0x10}[mn], b, rel(t, pc + 3)])
        if mn == 'DJNZ':
            need(2); o = self.classify(ar[0], pc); t = self.ev(ar[1], pc)
            if o[0] == 'R': return bytes([0xD8 + o[1], rel(t, pc + 2)])
            d = self.direct(ar[0], pc); return bytes([0xD5, byte(d), rel(t, pc + 3)])
        if mn == 'CJNE':
            need(3); o1 = self.classify(ar[0], pc); o2 = self.classify(ar[1], pc); t = self.ev(ar[2], pc)
            if o1[0] == 'A' and o2[0] == 'imm': return bytes([0xB4, byte(o2[1]), rel(t, pc + 3)])
            if o1[0] == 'A' and o2[0] == 'x': return bytes([0xB5, byte(self.direct(o2[1], pc)), rel(t, pc + 3)])
            if o1[0] == '@R' and o2[0] == 'imm': return bytes([0xB6 + o1[1], byte(o2[1]), rel(t, pc + 3)])
            if o1[0] == 'R' and o2[0] == 'imm': return bytes([0xB8 + o1[1], byte(o2[1]), rel(t, pc + 3)])
            raise AsmError("CJNE: operandos invalidos")
        if mn in ('INC','DEC'):
            need(1); o = self.classify(ar[0], pc); inc = (mn == 'INC'); b = 0x00 if inc else 0x10
            if o[0] == 'A': return bytes([b + 0x04])
            if o[0] == 'R': return bytes([b + 0x08 + o[1]])
            if o[0] == '@R': return bytes([b + 0x06 + o[1]])
            if o[0] == 'DPTR' and inc: return bytes([0xA3])
            if o[0] == 'x': return bytes([b + 0x05, byte(self.direct(o[1], pc))])
            raise AsmError("%s: operando invalido" % mn)
        if mn in ('ADD','ADDC','SUBB'):
            need(2); base = {'ADD':0x20,'ADDC':0x30,'SUBB':0x90}[mn]
            if self.classify(ar[0], pc)[0] != 'A': raise AsmError(mn + ": destino deve ser A")
            o = self.classify(ar[1], pc)
            if o[0] == 'imm': return bytes([base + 4, byte(o[1])])
            if o[0] == 'x': return bytes([base + 5, byte(self.direct(o[1], pc))])
            if o[0] == '@R': return bytes([base + 6 + o[1]])
            if o[0] == 'R': return bytes([base + 8 + o[1]])
            raise AsmError(mn + ": operando invalido")
        if mn in ('ANL','ORL','XRL'):
            need(2); base = {'ORL':0x40,'ANL':0x50,'XRL':0x60}[mn]
            o1 = self.classify(ar[0], pc); o2 = self.classify(ar[1], pc)
            if o1[0] == 'C' and mn != 'XRL':
                if o2[0] == '/bit': return bytes([0xB0 if mn == 'ANL' else 0xA0, o2[1]])
                return bytes([0x82 if mn == 'ANL' else 0x72, self.bitaddr(ar[1], pc)])
            if o1[0] == 'A':
                if o2[0] == 'imm': return bytes([base + 4, byte(o2[1])])
                if o2[0] == 'x': return bytes([base + 5, byte(self.direct(o2[1], pc))])
                if o2[0] == '@R': return bytes([base + 6 + o2[1]])
                if o2[0] == 'R': return bytes([base + 8 + o2[1]])
            if o1[0] == 'x':
                d = byte(self.direct(o1[1], pc))
                if o2[0] == 'A': return bytes([base + 2, d])
                if o2[0] == 'imm': return bytes([base + 3, d, byte(o2[1])])
            raise AsmError(mn + ": operandos invalidos")
        if mn in ('CLR','SETB','CPL'):
            need(1); o = self.classify(ar[0], pc)
            if o[0] == 'A':
                if mn == 'SETB': raise AsmError("SETB A invalido")
                return bytes([0xE4 if mn == 'CLR' else 0xF4])
            if o[0] == 'C': return bytes([{'CLR':0xC3,'SETB':0xD3,'CPL':0xB3}[mn]])
            return bytes([{'CLR':0xC2,'SETB':0xD2,'CPL':0xB2}[mn], self.bitaddr(ar[0], pc)])
        if mn == 'PUSH': need(1); return bytes([0xC0, byte(self.direct(ar[0], pc))])
        if mn == 'POP': need(1); return bytes([0xD0, byte(self.direct(ar[0], pc))])
        if mn == 'XCH':
            need(2); o2 = self.classify(ar[1], pc)
            if o2[0] == 'R': return bytes([0xC8 + o2[1]])
            if o2[0] == '@R': return bytes([0xC6 + o2[1]])
            if o2[0] == 'x': return bytes([0xC5, byte(self.direct(o2[1], pc))])
            raise AsmError("XCH invalido")
        if mn == 'XCHD':
            need(2); o2 = self.classify(ar[1], pc); return bytes([0xD6 + o2[1]])
        if mn == 'MOVC':
            need(2); o2 = self.classify(ar[1], pc)
            return bytes([0x93 if o2[0] == '@A+DPTR' else 0x83])
        if mn == 'MOVX':
            need(2); o1 = self.classify(ar[0], pc); o2 = self.classify(ar[1], pc)
            if o1[0] == 'A':
                if o2[0] == '@DPTR': return bytes([0xE0])
                if o2[0] == '@R': return bytes([0xE2 + o2[1]])
            else:
                if o1[0] == '@DPTR': return bytes([0xF0])
                if o1[0] == '@R': return bytes([0xF2 + o1[1]])
            raise AsmError("MOVX invalido")
        if mn == 'MOV': return self._mov(s, pc, final, byte)
        raise AsmError("mnemonico desconhecido: " + mn)

    def _mov(self, s, pc, final, byte):
        ar = s.args
        if len(ar) != 2: raise AsmError("MOV requer 2 operandos")
        o1 = self.classify(ar[0], pc); o2 = self.classify(ar[1], pc)
        k1, v1 = o1; k2, v2 = o2
        if k1 == 'A':
            if k2 == 'imm': return bytes([0x74, byte(v2)])
            if k2 == 'R': return bytes([0xE8 + v2])
            if k2 == '@R': return bytes([0xE6 + v2])
            if k2 == 'x': return bytes([0xE5, byte(self.direct(v2, pc))])
        if k1 == 'R':
            if k2 == 'imm': return bytes([0x78 + v1, byte(v2)])
            if k2 == 'A': return bytes([0xF8 + v1])
            if k2 == 'x': return bytes([0xA8 + v1, byte(self.direct(v2, pc))])
        if k1 == '@R':
            if k2 == 'imm': return bytes([0x76 + v1, byte(v2)])
            if k2 == 'A': return bytes([0xF6 + v1])
            if k2 == 'x': return bytes([0xA6 + v1, byte(self.direct(v2, pc))])
        if k1 == 'DPTR' and k2 == 'imm':
            return bytes([0x90, (v2 >> 8) & 0xFF, v2 & 0xFF])
        if k1 == 'C' and k2 == 'x': return bytes([0xA2, self.bitaddr(ar[1], pc)])
        if k1 == 'x' and k2 == 'C': return bytes([0x92, self.bitaddr(ar[0], pc)])
        if k1 == 'x':
            d = byte(self.direct(v1, pc))
            if k2 == 'A': return bytes([0xF5, d])
            if k2 == 'R': return bytes([0x88 + v2, d])
            if k2 == '@R': return bytes([0x86 + v2, d])
            if k2 == 'imm': return bytes([0x75, d, byte(v2)])
            if k2 == 'x': return bytes([0x85, byte(self.direct(v2, pc)), d])
        raise AsmError("MOV: combinacao de operandos invalida (%s, %s)" % (ar[0], ar[1]))

    def _jmp_call(self, s, pc, final, is_call):
        t = self.ev(s.args[0], pc) & 0xFFFF
        key = id(s)
        cur = self.grow.get(key, 2)
        if not is_call:
            d = t - (pc + 2)
            fits_s = -128 <= d <= 127
            fits_a = ((pc + 2) & 0xF800) == (t & 0xF800)
            need_size = 3
            if fits_s: need_size = 2
            elif fits_a: need_size = 2
            kind = 'S' if fits_s else ('A' if fits_a else 'L')
        else:
            fits_a = ((pc + 2) & 0xF800) == (t & 0xF800)
            need_size = 2 if fits_a else 3
            kind = 'A' if fits_a else 'L'
        if need_size > cur: self.grow[key] = need_size; cur = need_size
        if cur == 3 and not is_call:   # ja cresceu: usa LJMP
            return bytes([0x02, t >> 8, t & 0xFF])
        if cur == 3 and is_call:
            return bytes([0x12, t >> 8, t & 0xFF])
        if not is_call:
            d = t - (pc + 2)
            if -128 <= d <= 127: return bytes([0x80, d & 0xFF])
            return bytes([((t >> 8) & 7) << 5 | 0x01, t & 0xFF])
        return bytes([((t >> 8) & 7) << 5 | 0x11, t & 0xFF])

    # ---- passes
    def run_pass(self, final=False):
        seg = 'C'; pcs = {'C': 0, 'X': 0, 'D': 0, 'I': 0}
        self.undefined = set(); changed = False
        out = []   # (addr, bytes, stmt)
        for s in self.stmts:
            try:
                pc = pcs[seg]
                s.seg = seg; s.addr = pc
                if s.kind == 'def':
                    name = s.label; v = self.ev(s.args[0], pc)
                    t = s.mn
                    old = self.syms.get(name)
                    if old is None or old[0] != v: changed = True
                    self.syms[name] = (v, t)
                    continue
                if s.label and s.kind != 'def':
                    v = pc
                    old = self.syms.get(s.label)
                    if old is None or old[0] != v: changed = True
                    self.syms[s.label] = (v, 'CODE' if seg == 'C' else 'XDATA')
                if s.kind == 'label': continue
                mn = s.mn
                if s.kind == 'dir':
                    if mn == 'ORG': pcs[seg] = self.ev(s.args[0], pc) if s.args else pc
                    elif mn in ('CSEG','XSEG','DSEG','ISEG'):
                        seg = {'CSEG':'C','XSEG':'X','DSEG':'D','ISEG':'I'}[mn]
                        if s.args: pcs[seg] = self.ev(s.args[0], pc)
                    elif mn == 'DS': pcs[seg] += self.ev(s.args[0], pc)
                    elif mn == 'DB':
                        data = bytearray()
                        for a in s.args:
                            toks = tokenize(a)
                            if len(toks) == 1 and toks[0][0] == 'str' and len(toks[0][1]) != 1:
                                data += toks[0][1].encode('latin-1')
                            else:
                                v = self.ev(a, pc + len(data), toks)
                                if final and not (-128 <= v <= 255): raise AsmError("DB fora de faixa: %d" % v)
                                data.append(v & 0xFF)
                        if seg == 'C': out.append((pc, bytes(data), s))
                        pcs[seg] += len(data)
                    elif mn == 'DW':
                        data = bytearray()
                        for a in s.args:
                            v = self.ev(a, pc + len(data)) & 0xFFFF
                            data += bytes([v >> 8, v & 0xFF])
                        if seg == 'C': out.append((pc, bytes(data), s))
                        pcs[seg] += len(data)
                    elif mn == 'END': break
                    continue
                # instrucao
                code = self.encode(s, pc, final)
                out.append((pc, code, s)); pcs[seg] += len(code)
            except AsmError as e:
                self.errors.append("linha %d: %s\n    %s" % (s.no, e, s.line.strip()))
                if s.kind == 'ins': pcs[seg] += 2
        return out, changed

    def assemble(self):
        out = None
        for it in range(40):
            self.errors = []
            out, changed = self.run_pass(False)
            g = len(self.grow)
            if not changed and it > 0 and not self.undefined_unresolved(): break
        self.errors = []
        # mais um passo ate estabilizar o grow
        for _ in range(10):
            before = dict(self.grow)
            out, ch = self.run_pass(False)
            if before == self.grow and not ch: break
        self.errors = []
        out, ch = self.run_pass(True)
        if self.undefined:
            self.errors.append("simbolos indefinidos: " + ', '.join(sorted(self.undefined)))
        return out

    def undefined_unresolved(self):
        return bool(self.undefined)

# ---------------------------------------------------------------- saidas
def to_ihex(out):
    mem = {}
    for a, b, s in out:
        for i, x in enumerate(b): mem[a + i] = x
    lines = []; keys = sorted(mem); i = 0
    while i < len(keys):
        j = i
        while j + 1 < len(keys) and keys[j + 1] == keys[j] + 1 and (j + 1 - i) < 16: j += 1
        chunk = bytes(mem[k] for k in keys[i:j + 1]); a = keys[i]
        rec = bytes([len(chunk), a >> 8, a & 0xFF, 0]) + chunk
        lines.append(':' + rec.hex().upper() + '%02X' % ((-sum(rec)) & 0xFF))
        i = j + 1
    lines.append(':00000001FF')
    return '\n'.join(lines) + '\n', mem

def read_ihex(path):
    mem = {}
    for l in open(path):
        l = l.strip()
        if l.startswith(':') and l[7:9] == '00':
            n = int(l[1:3], 16); a = int(l[3:7], 16)
            for i, b in enumerate(bytes.fromhex(l[9:9 + 2 * n])): mem[a + i] = b
    return mem

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('src'); ap.add_argument('-o'); ap.add_argument('-b'); ap.add_argument('-l')
    ap.add_argument('--size', type=lambda x: int(x, 0), default=None)
    ap.add_argument('--fill', type=lambda x: int(x, 0), default=0xFF)
    ap.add_argument('--base', type=lambda x: int(x, 0), default=0)
    ap.add_argument('--compare')
    a = ap.parse_args()
    asm = Asm(); asm.load(a.src)
    out = asm.assemble()
    if asm.errors:
        print('ERROS:'); print('\n'.join(asm.errors[:40])); print('(%d erros)' % len(asm.errors))
        if a.compare is None: sys.exit(1)
    hx, mem = to_ihex(out)
    if a.o: open(a.o, 'w').write(hx)
    if a.b:
        lo = a.base; hi = (a.size + lo) if a.size else (max(mem) + 1)
        open(a.b, 'wb').write(bytes(mem.get(i, a.fill) for i in range(lo, hi)))
    if a.l:
        with open(a.l, 'w') as f:
            # listagem completa: TODAS as linhas do fonte; endereco e bytes onde houver
            m = {s.no: (ad, b) for ad, b, s in out}
            for i, texto in enumerate(open(a.src, encoding='utf-8', errors='replace').read().split('\n'), 1):
                if i in m:
                    ad, b = m[i]
                    f.write('%04X  %-12s %s\n' % (ad, b[:4].hex().upper() + ('..' if len(b) > 4 else ''), texto.rstrip()))
                else:
                    f.write('%-18s %s\n' % ('', texto.rstrip()))
            f.write('\nSIMBOLOS\n')
            for k, (v, t) in sorted(asm.syms.items()): f.write('%-24s %-6s %04X\n' % (k, t, v & 0xFFFF))
    print('bytes montados: %d  faixa %04X-%04X  erros: %d' % (len(mem), min(mem), max(mem), len(asm.errors)))
    if a.compare:
        ref = read_ihex(a.compare)
        d = [k for k in sorted(set(mem) | set(ref)) if mem.get(k) != ref.get(k)]
        print('comparacao com %s: %d diferencas' % (a.compare, len(d)))
        for k in d[:30]: print('  %04X  meu=%s ref=%s' % (k, mem.get(k), ref.get(k)))

if __name__ == '__main__':
    main()
