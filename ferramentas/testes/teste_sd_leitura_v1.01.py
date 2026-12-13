import sys; sys.path.insert(0,'/tmp'); sys.path.insert(0,'/tmp/sd')
exec(open('t_fat1.py').read().split("cfgs=")[0])
kind,spc=int(sys.argv[1]),int(sys.argv[2]); sdhc=(len(sys.argv)<6); nm=sys.argv[3]; n=int(sys.argv[4])
big=prog(n)
tot=40960 if kind==16 else (70000 if spc==1 else 600000)
im=make_fs(kind=kind,total=tot,spc=spc)
add_file(im,'GRANDE.BAS',big)
sd=SD(im,sdhc=sdhc)
fl=read_ihex('/tmp/sd/h1.hex'); f=bytearray([0xFF]*0x2000)
for a,v in fl.items(): f[a]=v
b=Board(flash=bytes(f)); c=CPU(b,ea=1); c.sd=sd
for i,ch in enumerate(nm.encode()): b.sram[0x7F78+i]=ch
c.run(30_000_000)
print('len',len(big),'init',b.sram[0x7FB0],'mount',b.sram[0x7FB1],'files',b.sram[0x7FB2],'load',b.sram[0x7FB3],'ok:',bytes(b.sram[0x200:0x200+len(big)])==big,'reads',sd.nrd)
print([x for x in sd.log if x[0]=='CMD' and x[1]==17][:40])
