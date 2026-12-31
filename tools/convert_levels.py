"""Unpack every original level and the colour-number sheets the game rules need.   run from the project root
  python tools/convert_levels.py        writes game/data/levels/*.bin, game/data/decorNN.bin, sprNNx.bin, trig.bin"""
import os,glob,struct,sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));import convert as c
def sheet(f):w,h,rows,_=c.lbm(f);assert w==320,f;return b''.join(bytes(r[:320]) for r in rows)
def main(worlds):
    os.makedirs('game/data/levels',exist_ok=True)
    for f in sorted(glob.glob('source/dat/data*.bin')):
        n=int(os.path.basename(f)[4:-4]);o=c.unrle(open(f,'rb').read())[:25518]
        dec=struct.unpack_from('<H',o,7960)[0]+1
        if dec in worlds:open('game/data/levels/level%02d.bin'%n,'wb').write(o)
    for w in worlds:
        open('game/data/decor%02d.bin'%w,'wb').write(sheet('source/dec/decor%02d.lbm'%w))
        for s in 'ab':open('game/data/spr%02d%s.bin'%(w,s),'wb').write(sheet('source/spr/spr%02d%s.lbm'%(w,s)))
    m=open('tools/verify/fury_loaded.mem','rb').read();D=0x1aaa0     # the original's sine and cosine tables, 720 steps, 640 = 1.0
    open('game/data/trig.bin','wb').write(m[D+0xc4ff:D+0xc4ff+1440]+struct.pack('<720h',*[-v for v in struct.unpack_from('<720h',m,D+0xca9f)]))
if __name__=='__main__':main([int(a) for a in sys.argv[1:]] or [1])
