#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
emu51.py - emulador MCS-51/AT89S52 em Python para testar o monitor e o BASIC-52
antes de ir para a bancada. Modela a placa VCF-8031 modificada:
  - flash interna 0000-1FFF (EA=1)
  - SRAM 32K em 0000-7FFF (dados) e visivel como codigo em 2000-7FFF (hipotese a validar)
  - EEPROM X28C256 em 8000-FFFF, mesmo endereco em codigo e dados (/OE = /PSEN . /RD)
  - UART com temporizacao real de bits (BASIC-52 mede o baud pelo Timer 2)
Tabajara Labs - Placa Mutirao Homebrew.
"""
import sys, collections

XTAL = 11059200
CPS = XTAL / 12.0           # ciclos de maquina por segundo

SFR_NAMES = {0x80:'P0',0x81:'SP',0x82:'DPL',0x83:'DPH',0x87:'PCON',0x88:'TCON',0x89:'TMOD',
 0x8A:'TL0',0x8B:'TL1',0x8C:'TH0',0x8D:'TH1',0x90:'P1',0x98:'SCON',0x99:'SBUF',0xA0:'P2',
 0xA8:'IE',0xB0:'P3',0xB8:'IP',0xC8:'T2CON',0xC9:'T2MOD',0xCA:'RCAP2L',0xCB:'RCAP2H',
 0xCC:'TL2',0xCD:'TH2',0xD0:'PSW',0xE0:'ACC',0xF0:'B'}

PARITY = [bin(i).count('1') & 1 for i in range(256)]

class Board:
    """memoria externa da placa + EEPROM com modelo de escrita por pagina"""
    def __init__(self, flash=None, eeprom_init=None, sram_code=True):
        self.flash = bytearray(0x2000 if flash is None else 0)
        if flash is not None: self.flash = bytearray(flash.ljust(0x2000, b'\xff'))
        else: self.flash = bytearray(b'\xff' * 0x2000)
        self.sram = bytearray(0x8000)
        self.ee = bytearray(b'\xff' * 0x8000)
        if eeprom_init:
            for a, v in eeprom_init.items(): self.ee[a - 0x8000] = v
        self.sram_code = sram_code
        self.cycles = 0
        # estado de escrita do X28C256
        self.page_buf = {}        # endereco -> byte
        self.page_base = None
        self.last_wr = -10**9
        self.busy_until = -1
        self.last_written = 0
        self.warnings = []
        self.ee_writes = 0

    def _commit(self):
        for a, v in self.page_buf.items(): self.ee[a - 0x8000] = v
        self.page_buf = {}; self.page_base = None
        self.busy_until = self.cycles + 9216       # ~10 ms
        self.ee_writes += 1

    def ee_poll(self):
        if self.page_buf and self.cycles - self.last_wr > 109:   # >100us: fim da janela de carga
            self._commit()

    def read_code(self, a, ea_internal=True):
        a &= 0xFFFF
        if a < 0x2000 and ea_internal: return self.flash[a]
        if a >= 0x8000: return self.read_ee(a)
        if self.sram_code and a >= 0x2000: return self.sram[a]
        return 0xFF

    def read_ee(self, a):
        self.ee_poll()
        if self.cycles < self.busy_until:
            return (self.last_written ^ 0x80) & 0xFF   # DQ7 invertido durante o ciclo interno
        return self.ee[a - 0x8000]

    def read_x(self, a):
        a &= 0xFFFF
        if a < 0x8000: return self.sram[a]
        return self.read_ee(a)

    def write_x(self, a, v):
        a &= 0xFFFF
        if a < 0x8000: self.sram[a] = v; return
        self.ee_poll()
        if self.cycles < self.busy_until:
            self.warnings.append("escrita na EEPROM durante ciclo interno em %04X (ciclo %d)" % (a, self.cycles))
            return
        base = a & 0xFFC0
        if self.page_buf and base != self.page_base:
            self._commit()
            if self.cycles < self.busy_until:
                self.warnings.append("escrita em outra pagina durante ciclo interno em %04X" % a); return
        self.page_base = base
        self.page_buf[a] = v; self.last_wr = self.cycles; self.last_written = v


class CPU:
    def __init__(self, board, ea=1, trace=False):
        self.b = board
        self.iram = bytearray(256)
        self.sfr = bytearray(128)           # indice = addr-0x80
        self.pc = 0
        self.cyc = 0
        self.ea = ea
        self.trace = trace
        self.sfr[0x90-0x80] = 0xFF; self.sfr[0xA0-0x80] = 0xFF; self.sfr[0xB0-0x80] = 0xFF; self.sfr[0x80-0x80] = 0xFF
        self.sfr[0x81-0x80] = 7
        self.tx = bytearray()
        self.rx_frames = []        # (inicio_ciclo, byte, ciclos_por_bit)
        self.rx_cur = None
        self.rx_ready = collections.deque()
        self.skip_irq = False
        self.irq_active = []       # pilha de niveis de prioridade em atendimento
        self.tx_done_at = None
        self.in_isr = False
        self.halted = False
        self.pin_p3 = 0xFF
        self.breaks = set()
        self.log_io = None

    # -------------------------------------------------- registradores / SFR
    def R(self, n):  return self.iram[((self.psw() >> 3) & 3) * 8 + n]
    def setR(self, n, v): self.iram[((self.psw() >> 3) & 3) * 8 + n] = v & 0xFF
    def psw(self): return self.sfr[0x50]
    def acc(self): return self.sfr[0x60]
    def dptr(self): return (self.sfr[3] << 8) | self.sfr[2]
    def setdptr(self, v): self.sfr[3] = (v >> 8) & 0xFF; self.sfr[2] = v & 0xFF

    def update_parity(self):
        p = self.sfr[0x50]
        self.sfr[0x50] = (p & 0xFE) | PARITY[self.sfr[0x60]]

    def rxd_level(self):
        """nivel do pino RXD no ciclo atual (frames injetados)"""
        c = self.cyc
        for (t0, byte, bc) in self.rx_frames:
            if c < t0: continue
            k = (c - t0) / bc
            if k < 10:
                i = int(k)
                if i == 0: return 0
                if i <= 8: return (byte >> (i - 1)) & 1
                return 1
        return 1

    def read_port3(self):
        v = self.sfr[0xB0 - 0x80]
        return (v & 0xFE) | (self.rxd_level() & v & 1 if True else 0) if False else ((v & 0xFE) | (self.rxd_level() & (v & 1)))

    def read_direct(self, a, latch=False):
        if a < 0x80: return self.iram[a]
        n = a - 0x80
        if a == 0x90 and not latch and (getattr(self,'i2c',None) or getattr(self,'sd',None)):
            v = self.sfr[n]
            if getattr(self,'i2c',None): v = v & ~1 | (self.i2c.sda_line() & v & 1)
            if getattr(self,'sd',None): v = (v & ~0x10) | ((self.sd.miso() & (v >> 4) & 1) << 4)   # MISO = P1.4
            return v
        if a == 0xB0 and not latch: return self.read_port3()
        if a == 0xD0: self.update_parity()
        return self.sfr[n]

    def write_direct(self, a, v):
        v &= 0xFF
        if a < 0x80: self.iram[a] = v; return
        n = a - 0x80
        if a == 0x99:            # SBUF: transmite
            if self.log_io: pass
            self.tx.append(v)
            self.tx_done_at = self.cyc + (20 if getattr(self,'fast_tx',False) else (int(self.bit_cycles() * 10) if self.bit_cycles() else 20))
            return
        if a == 0xA6: return     # WDTRST: ignora
        self.sfr[n] = v
        if a == 0x90 and getattr(self,'i2c',None): self.i2c.write(v & 1, (v >> 1) & 1)
        if a == 0x90 and getattr(self,'sd',None): self.sd.port1(v)
        if a == 0xB0 and getattr(self,'sd',None): self.sd.port3(v)
        if a == 0xE0: self.update_parity()

    def read_bit(self, b):
        if b < 0x80: return (self.iram[0x20 + (b >> 3)] >> (b & 7)) & 1
        return (self.read_direct(b & 0xF8, latch=False) >> (b & 7)) & 1

    def write_bit(self, b, v):
        if b < 0x80:
            i = 0x20 + (b >> 3); m = 1 << (b & 7)
            self.iram[i] = (self.iram[i] | m) if v else (self.iram[i] & ~m)
        else:
            a = b & 0xF8; m = 1 << (b & 7)
            cur = self.read_direct(a, latch=True)
            self.write_direct(a, (cur | m) if v else (cur & ~m))

    def get_c(self): return (self.sfr[0x50] >> 7) & 1
    def set_c(self, v):
        self.sfr[0x50] = (self.sfr[0x50] & 0x7F) | (0x80 if v else 0)

    # -------------------------------------------------- baud / UART
    def bit_cycles(self):
        """ciclos de maquina por bit da UART no modo 1, conforme timers"""
        t2 = self.sfr[0xC8 - 0x80]; scon = self.sfr[0x98 - 0x80]
        smod = 1 if self.sfr[0x87 - 0x80] & 0x80 else 0
        if t2 & 0x30:          # RCLK/TCLK: gerador de baud pelo Timer 2 (clock fosc/2)
            rc = (self.sfr[0xCB - 0x80] << 8) | self.sfr[0xCA - 0x80]
            states = (65536 - rc) * 16     # estados (fosc/2) por bit
            return states / 6.0
        th1 = self.sfr[0x8D - 0x80]
        if (self.sfr[0x89 - 0x80] & 0x30) == 0x20 and self.sfr[0x88 - 0x80] & 0x40:
            # timer 1 modo 2: overflow a cada (256-TH1) ciclos; baud = 2^smod/32 * overflows
            ov = 256 - th1
            return ov * 32.0 / (2 if smod else 1)
        return None

    def inject(self, data, baud=9600, gap_cycles=0):
        """injeta bytes recebidos pela serial com tempo de bit real"""
        bc = CPS / baud
        t = max(self.cyc, getattr(self, '_rx_end', 0)) + gap_cycles + 50
        for ch in data:
            self.rx_frames.append((t, ch, bc))
            t += int(bc * 10) + 2
        self._rx_end = t
        self._rx_baud = baud

    def uart_tick(self):
        scon = self.sfr[0x98 - 0x80]
        # fim de transmissao
        if self.tx_done_at is not None and self.cyc >= self.tx_done_at:
            self.sfr[0x98 - 0x80] |= 0x02; self.tx_done_at = None
        # recepcao (modo 1): quando um quadro termina e REN=1
        if scon & 0x10 and self.rx_frames:
            t0, byte, bc = self.rx_frames[0]
            my = self.bit_cycles()
            if self.cyc >= t0 + bc * 9.5:
                self.rx_frames.pop(0)
                if my and abs(my - bc) / bc < 0.06:
                    if not (self.sfr[0x98 - 0x80] & 0x01):
                        self.sfr[0x99 - 0x80] = byte; self.sfr[0x98 - 0x80] |= 0x01
                        self.rx_ready.append(byte)
                    else:
                        self.rx_over = getattr(self, 'rx_over', 0) + 1
                else:
                    self.rx_bad = getattr(self, 'rx_bad', 0) + 1
        elif self.rx_frames:
            t0, byte, bc = self.rx_frames[0]
            if self.cyc >= t0 + bc * 10 and not (scon & 0x10):
                pass

    # -------------------------------------------------- timers
    def timers(self, n):
        tm = self.sfr[0x89 - 0x80]; tc = self.sfr[0x88 - 0x80]
        for i in range(n):
            # timer 0
            if tc & 0x10:
                m = tm & 3
                self._tick01(0, m)
            if tc & 0x40:
                m = (tm >> 4) & 3
                self._tick01(1, m)
            t2 = self.sfr[0xC8 - 0x80]
            if t2 & 0x04:
                self._tick2(t2)
            tc = self.sfr[0x88 - 0x80]
        self.cyc += n; self.b.cycles = self.cyc
        self.uart_tick()

    def _tick01(self, t, m):
        tl = 0x8A + t; th = 0x8C + t; L = tl - 0x80; H = th - 0x80
        tm = self.sfr[0x89 - 0x80]
        if tm & (0x04 if t == 0 else 0x40): return         # modo contador: ignora pinos
        if m == 1:
            v = ((self.sfr[H] << 8) | self.sfr[L]) + 1
            if v > 0xFFFF:
                v = 0; self.sfr[0x88 - 0x80] |= (0x20 if t == 0 else 0x80)
            self.sfr[H] = v >> 8; self.sfr[L] = v & 0xFF
        elif m == 2:
            v = self.sfr[L] + 1
            if v > 0xFF:
                v = self.sfr[H]; self.sfr[0x88 - 0x80] |= (0x20 if t == 0 else 0x80)
            self.sfr[L] = v
        elif m == 0:
            v = ((self.sfr[H] << 5) | (self.sfr[L] & 0x1F)) + 1
            if v > 0x1FFF:
                v = 0; self.sfr[0x88 - 0x80] |= (0x20 if t == 0 else 0x80)
            self.sfr[H] = (v >> 5) & 0xFF; self.sfr[L] = v & 0x1F
        elif m == 3 and t == 0:
            v = self.sfr[L] + 1
            if v > 0xFF: v = 0; self.sfr[0x88 - 0x80] |= 0x20
            self.sfr[L] = v

    def _tick2(self, t2):
        if t2 & 0x30:      # gerador de baud: conta a cada estado (6x por ciclo), sem flag
            rc = (self.sfr[0xCB - 0x80] << 8) | self.sfr[0xCA - 0x80]
            v = ((self.sfr[0xCD - 0x80] << 8) | self.sfr[0xCC - 0x80]) + 6
            while v > 0xFFFF: v = rc + (v - 0x10000)
            self.sfr[0xCD - 0x80] = v >> 8; self.sfr[0xCC - 0x80] = v & 0xFF
            return
        if t2 & 0x02: return    # contador externo: ignora
        v = ((self.sfr[0xCD - 0x80] << 8) | self.sfr[0xCC - 0x80]) + 1
        if v > 0xFFFF:
            self.sfr[0xC8 - 0x80] |= 0x80       # TF2
            v = ((self.sfr[0xCB - 0x80] << 8) | self.sfr[0xCA - 0x80]) if not (t2 & 0x01) else 0
        self.sfr[0xCD - 0x80] = v >> 8; self.sfr[0xCC - 0x80] = v & 0xFF

    # -------------------------------------------------- interrupcoes
    def check_irq(self):
        ie = self.sfr[0xA8 - 0x80]
        if not (ie & 0x80): return False
        ip = self.sfr[0xB8 - 0x80]
        tc = self.sfr[0x88 - 0x80]; scon = self.sfr[0x98 - 0x80]; t2 = self.sfr[0xC8 - 0x80]
        src = []   # (bit_prio, ordem, vetor, flagclear)
        if (ie & 0x01) and (tc & 0x02): src.append((0, 0x03))
        if (ie & 0x02) and (tc & 0x20): src.append((1, 0x0B))
        if (ie & 0x04) and (tc & 0x08): src.append((2, 0x13))
        if (ie & 0x08) and (tc & 0x80): src.append((3, 0x1B))
        if (ie & 0x10) and (scon & 0x03): src.append((4, 0x23))
        if (ie & 0x20) and (t2 & 0xC0): src.append((5, 0x2B))
        if not src: return False
        cur = self.irq_active[-1] if self.irq_active else -1
        for order, vec in src:     # ordem natural de prioridade
            hi = 1 if (ip >> order) & 1 else 0
            if hi > cur:
                self.irq_active.append(hi)
                if vec == 0x03 and not (tc & 0x01): self.sfr[0x88 - 0x80] &= ~0x02
                if vec == 0x13 and not (tc & 0x04): self.sfr[0x88 - 0x80] &= ~0x08
                if vec == 0x0B: self.sfr[0x88 - 0x80] &= ~0x20
                if vec == 0x1B: self.sfr[0x88 - 0x80] &= ~0x80
                self.push16(self.pc); self.pc = vec
                self.timers(2)
                return True
        return False

    def push16(self, v):
        sp = (self.sfr[1] + 1) & 0xFF; self.iram[sp] = v & 0xFF
        sp = (sp + 1) & 0xFF; self.iram[sp] = v >> 8; self.sfr[1] = sp

    def pop16(self):
        sp = self.sfr[1]; hi = self.iram[sp]; sp = (sp - 1) & 0xFF
        lo = self.iram[sp]; sp = (sp - 1) & 0xFF; self.sfr[1] = sp
        return (hi << 8) | lo

    # -------------------------------------------------- busca
    def fetch(self):
        v = self.b.read_code(self.pc, True) if self.ea else self.b.read_code(self.pc, False)
        self.pc = (self.pc + 1) & 0xFFFF
        return v

    def rel(self, r):
        return (self.pc + (r - 256 if r > 127 else r)) & 0xFFFF

    def add(self, a, b, c):
        r = a + b + c
        cy = r > 0xFF
        ac = ((a & 0xF) + (b & 0xF) + c) > 0xF
        ov = ((a ^ r) & (b ^ r) & 0x80) != 0
        self.setflags(cy, ac, ov)
        return r & 0xFF

    def sub(self, a, b, c):
        r = a - b - c
        cy = r < 0
        ac = ((a & 0xF) - (b & 0xF) - c) < 0
        ov = ((a ^ b) & (a ^ r) & 0x80) != 0
        self.setflags(cy, ac, ov)
        return r & 0xFF

    def setflags(self, cy, ac, ov):
        p = self.sfr[0x50] & 0x3B
        if cy: p |= 0x80
        if ac: p |= 0x40
        if ov: p |= 0x04
        self.sfr[0x50] = p

    # -------------------------------------------------- execucao
    def step(self):
        if self.trace: pass
        if self.skip_irq: self.skip_irq = False
        elif self.check_irq(): return
        pc0 = self.pc
        op = self.fetch()
        n = self.exec(op, pc0)
        self.timers(n)
        self.update_parity()

    def exec(self, op, pc0):
        A = self.sfr; F = self.fetch
        hi = op >> 4; lo = op & 0xF
        # --- operacoes por coluna
        if op == 0x00: return 1
        if lo == 1:                       # AJMP / ACALL
            a8 = F(); addr = (self.pc & 0xF800) | ((op >> 5) << 8) | a8
            if op & 0x10: self.push16(self.pc)
            self.pc = addr; return 2
        if op == 0x02: h = F(); l = F(); self.pc = (h << 8) | l; return 2
        if op == 0x12: h = F(); l = F(); self.push16(self.pc); self.pc = (h << 8) | l; return 2
        if op == 0x22: self.pc = self.pop16(); return 2
        if op == 0x32:
            self.pc = self.pop16()
            if self.irq_active: self.irq_active.pop()
            self.skip_irq = True
            return 2
        if op == 0x80: r = F(); self.pc = self.rel(r); return 2
        if op == 0x73: self.pc = (self.dptr() + A[0x60]) & 0xFFFF; return 2
        if op == 0x40: r = F(); (self.get_c() and setattr(self, 'pc', self.rel(r))); return 2
        if op == 0x50: r = F(); ((not self.get_c()) and setattr(self, 'pc', self.rel(r))); return 2
        if op == 0x60: r = F(); ((A[0x60] == 0) and setattr(self, 'pc', self.rel(r))); return 2
        if op == 0x70: r = F(); ((A[0x60] != 0) and setattr(self, 'pc', self.rel(r))); return 2
        if op in (0x10, 0x20, 0x30):
            b = F(); r = F(); v = self.read_bit(b)
            if op == 0x20 and v: self.pc = self.rel(r)
            elif op == 0x30 and not v: self.pc = self.rel(r)
            elif op == 0x10 and v: self.write_bit(b, 0); self.pc = self.rel(r)
            return 2
        # --- grupos ALU: ADD 2x, ADDC 3x, ORL 4x, ANL 5x, XRL 6x, SUBB 9x (colunas 4..F)
        if hi in (2, 3, 4, 5, 6, 9) and lo >= 4:
            if lo == 4: src = F(); cyc = 1
            elif lo == 5: src = self.read_direct(F()); cyc = 1
            elif lo in (6, 7): src = self.iram[self.R(lo - 6)]; cyc = 1
            else: src = self.R(lo - 8); cyc = 1
            a = A[0x60]
            if hi == 2: A[0x60] = self.add(a, src, 0)
            elif hi == 3: A[0x60] = self.add(a, src, self.get_c())
            elif hi == 9: A[0x60] = self.sub(a, src, self.get_c())
            elif hi == 4: A[0x60] = a | src
            elif hi == 5: A[0x60] = a & src
            else: A[0x60] = a ^ src
            return cyc
        if hi in (4, 5, 6) and lo in (2, 3):
            d = F()
            if lo == 3: im = F()
            v = self.read_direct(d, latch=True)
            s = A[0x60] if lo == 2 else im
            self.write_direct(d, (v | s) if hi == 4 else (v & s) if hi == 5 else (v ^ s))
            return 1 if lo == 2 else 2
        if op == 0x72: b = F(); self.set_c(self.get_c() | self.read_bit(b)); return 2
        if op == 0xA0: b = F(); self.set_c(self.get_c() | (1 - self.read_bit(b))); return 2
        if op == 0x82: b = F(); self.set_c(self.get_c() & self.read_bit(b)); return 2
        if op == 0xB0: b = F(); self.set_c(self.get_c() & (1 - self.read_bit(b))); return 2
        # --- INC / DEC
        if op == 0x04: A[0x60] = (A[0x60] + 1) & 0xFF; return 1
        if op == 0x14: A[0x60] = (A[0x60] - 1) & 0xFF; return 1
        if op == 0x05: d = F(); self.write_direct(d, (self.read_direct(d, True) + 1) & 0xFF); return 1
        if op == 0x15: d = F(); self.write_direct(d, (self.read_direct(d, True) - 1) & 0xFF); return 1
        if op in (0x06, 0x07): i = self.R(op - 6); self.iram[i] = (self.iram[i] + 1) & 0xFF; return 1
        if op in (0x16, 0x17): i = self.R(op - 0x16); self.iram[i] = (self.iram[i] - 1) & 0xFF; return 1
        if 0x08 <= op <= 0x0F: self.setR(op - 8, self.R(op - 8) + 1); return 1
        if 0x18 <= op <= 0x1F: self.setR(op - 0x18, self.R(op - 0x18) - 1); return 1
        if op == 0xA3: self.setdptr((self.dptr() + 1) & 0xFFFF); return 2
        # --- rotacoes
        if op == 0x03: a = A[0x60]; A[0x60] = ((a >> 1) | (a << 7)) & 0xFF; return 1
        if op == 0x23: a = A[0x60]; A[0x60] = ((a << 1) | (a >> 7)) & 0xFF; return 1
        if op == 0x13: a = A[0x60]; c = a & 1; A[0x60] = (a >> 1) | (self.get_c() << 7); self.set_c(c); return 1
        if op == 0x33: a = A[0x60]; c = a >> 7; A[0x60] = ((a << 1) & 0xFF) | self.get_c(); self.set_c(c); return 1
        if op == 0xC4: a = A[0x60]; A[0x60] = ((a << 4) | (a >> 4)) & 0xFF; return 1
        if op == 0xE4: A[0x60] = 0; return 1
        if op == 0xF4: A[0x60] ^= 0xFF; return 1
        if op == 0xD4:
            a = A[0x60]; p = A[0x50]; c = self.get_c()
            if (a & 0xF) > 9 or (p & 0x40):
                a += 6
                if a > 0xFF: c = 1
            if (a >> 4) > 9 or c:
                a += 0x60
                if a > 0xFF: c = 1
            A[0x60] = a & 0xFF; self.set_c(c); return 1
        if op == 0xA4:
            r = A[0x60] * A[0x70]; A[0x60] = r & 0xFF; A[0x70] = r >> 8
            p = A[0x50] & 0x7B;
            if r > 0xFF: p |= 0x04
            A[0x50] = p; return 4
        if op == 0x84:
            a = A[0x60]; b = A[0x70]; p = A[0x50] & 0x7B
            if b == 0: p |= 0x04
            else: A[0x60] = a // b; A[0x70] = a % b
            A[0x50] = p; return 4
        # --- MOV
        if op == 0x74: A[0x60] = F(); return 1
        if op == 0x75: d = F(); v = F(); self.write_direct(d, v); return 2
        if op in (0x76, 0x77): v = F(); self.iram[self.R(op - 0x76)] = v; return 1
        if 0x78 <= op <= 0x7F: self.setR(op - 0x78, F()); return 1
        if op == 0x85: s = F(); d = F(); self.write_direct(d, self.read_direct(s)); return 2
        if op in (0x86, 0x87): d = F(); self.write_direct(d, self.iram[self.R(op - 0x86)]); return 2
        if 0x88 <= op <= 0x8F: d = F(); self.write_direct(d, self.R(op - 0x88)); return 2
        if op == 0x90: h = F(); l = F(); self.setdptr((h << 8) | l); return 2
        if op in (0xA6, 0xA7): d = F(); self.iram[self.R(op - 0xA6)] = self.read_direct(d); return 2
        if 0xA8 <= op <= 0xAF: d = F(); self.setR(op - 0xA8, self.read_direct(d)); return 2
        if op == 0xE5: d = F(); A[0x60] = self.read_direct(d); return 1
        if op in (0xE6, 0xE7): A[0x60] = self.iram[self.R(op - 0xE6)]; return 1
        if 0xE8 <= op <= 0xEF: A[0x60] = self.R(op - 0xE8); return 1
        if op == 0xF5: d = F(); self.write_direct(d, A[0x60]); return 1
        if op in (0xF6, 0xF7): self.iram[self.R(op - 0xF6)] = A[0x60]; return 1
        if 0xF8 <= op <= 0xFF: self.setR(op - 0xF8, A[0x60]); return 1
        if op == 0xA2: b = F(); self.set_c(self.read_bit(b)); return 1
        if op == 0x92: b = F(); self.write_bit(b, self.get_c()); return 2
        if op == 0x93: A[0x60] = self.b.read_code(self.dptr() + A[0x60], self.ea); return 2
        if op == 0x83: A[0x60] = self.b.read_code(self.pc + A[0x60], self.ea); return 2
        if op == 0xE0: A[0x60] = self.xr(self.dptr()); return 2
        if op in (0xE2, 0xE3): A[0x60] = self.xr((A[0xA0 - 0x80] << 8) | self.R(op - 0xE2)); return 2
        if op == 0xF0: self.xw(self.dptr(), A[0x60]); return 2
        if op in (0xF2, 0xF3): self.xw((A[0xA0 - 0x80] << 8) | self.R(op - 0xF2), A[0x60]); return 2
        # --- pilha, troca
        if op == 0xC0: d = F(); sp = (A[1] + 1) & 0xFF; A[1] = sp; self.iram[sp] = self.read_direct(d); return 2
        if op == 0xD0: d = F(); sp = A[1]; v = self.iram[sp]; A[1] = (sp - 1) & 0xFF; self.write_direct(d, v); return 2
        if op == 0xC5: d = F(); t = self.read_direct(d, True); self.write_direct(d, A[0x60]); A[0x60] = t; return 1
        if op in (0xC6, 0xC7): i = self.R(op - 0xC6); t = self.iram[i]; self.iram[i] = A[0x60]; A[0x60] = t; return 1
        if 0xC8 <= op <= 0xCF: t = self.R(op - 0xC8); self.setR(op - 0xC8, A[0x60]); A[0x60] = t; return 1
        if op in (0xD6, 0xD7):
            i = self.R(op - 0xD6); t = self.iram[i]; a = A[0x60]
            self.iram[i] = (t & 0xF0) | (a & 0x0F); A[0x60] = (a & 0xF0) | (t & 0x0F); return 1
        # --- bits
        if op == 0xC3: self.set_c(0); return 1
        if op == 0xD3: self.set_c(1); return 1
        if op == 0xB3: self.set_c(1 - self.get_c()); return 1
        if op == 0xC2: self.write_bit(F(), 0); return 1
        if op == 0xD2: self.write_bit(F(), 1); return 1
        if op == 0xB2: b = F(); self.write_bit(b, 1 - self.read_bit(b)); return 1
        # --- CJNE / DJNZ
        if op == 0xB4: im = F(); r = F(); a = A[0x60]; self.set_c(a < im); (a != im) and setattr(self, 'pc', self.rel(r)); return 2
        if op == 0xB5: d = F(); r = F(); a = A[0x60]; v = self.read_direct(d); self.set_c(a < v); (a != v) and setattr(self, 'pc', self.rel(r)); return 2
        if op in (0xB6, 0xB7): im = F(); r = F(); v = self.iram[self.R(op - 0xB6)]; self.set_c(v < im); (v != im) and setattr(self, 'pc', self.rel(r)); return 2
        if 0xB8 <= op <= 0xBF: im = F(); r = F(); v = self.R(op - 0xB8); self.set_c(v < im); (v != im) and setattr(self, 'pc', self.rel(r)); return 2
        if op == 0xD5:
            d = F(); r = F(); v = (self.read_direct(d, True) - 1) & 0xFF; self.write_direct(d, v)
            if v: self.pc = self.rel(r)
            return 2
        if 0xD8 <= op <= 0xDF:
            r = F(); v = (self.R(op - 0xD8) - 1) & 0xFF; self.setR(op - 0xD8, v)
            if v: self.pc = self.rel(r)
            return 2
        if op == 0xA5: return 1
        raise RuntimeError("opcode nao tratado %02X em %04X" % (op, pc0))

    def xr(self, a):
        return self.b.read_x(a)
    def xw(self, a, v):
        self.b.write_x(a, v)

    # -------------------------------------------------- execucao de alto nivel
    def run(self, max_cycles, until_pc=None, quiet_cycles=None):
        end = self.cyc + max_cycles
        last_tx = len(self.tx); last_change = self.cyc
        while self.cyc < end:
            if until_pc is not None and self.pc in until_pc: return 'pc'
            self.step()
            if len(self.tx) != last_tx:
                last_tx = len(self.tx); last_change = self.cyc
            elif quiet_cycles and self.cyc - last_change > quiet_cycles and not self.rx_frames:
                return 'quiet'
        return 'limit'

    def text(self):
        return self.tx.decode('latin-1')


def read_ihex(path):
    mem = {}
    for l in open(path):
        l = l.strip()
        if l.startswith(':') and l[7:9] == '00':
            n = int(l[1:3], 16); a = int(l[3:7], 16)
            for i, b in enumerate(bytes.fromhex(l[9:9 + 2 * n])): mem[a + i] = b
    return mem
