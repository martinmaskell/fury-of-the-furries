"""Runs the original fury.exe game loop, one whole tick at a time, in a CPU emulator with a small VGA card model.
usage: python tools/verify/original_game.py <level> <seed> <runs> <ticks> <inputs.txt> <out.txt>     (needs: pip install unicorn)
Then run game/tests/trace_game.gd on the same inputs; tools/verify/compare.sh does both and compares."""
import sys,struct,random,os
from unicorn import *;from unicorn.x86_const import *
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)),'../..'))
LV,SEED,RUNS,TICKS=map(int,sys.argv[1:5])
CS,DS=0x1a3,0x1aaa;C=CS*16;D=DS*16
mem=bytearray(open('tools/verify/fury_loaded.mem','rb').read());mem+=bytes(0x110000-len(mem))
lvl=open('game/data/levels/level%02d.bin'%LV,'rb').read();mem[D+0x5595:D+0x5595+len(lvl)]=lvl
def m16(o):return struct.unpack_from('<H',mem,D+o)[0]
def p16(o,v):struct.pack_into('<H',mem,D+o,v&0xffff)
TW,TH=struct.unpack_from('<2H',lvl);W,H=TW*16,TH*16;SOL=struct.unpack_from('<H',lvl,7966)[0]
dec=open('game/data/decor%02d.bin'%(m16(0x74ad)+1),'rb').read()
spr=open('game/data/spr%02d%s.bin'%(m16(0x74ad)+1,'ab'[m16(0xb921)==1]),'rb').read()
bg=bytearray(W*H)
for ty in range(TH):
    for tx in range(TW):
        a,b=lvl[4+2*(ty*78+tx)],lvl[5+2*(ty*78+tx)]
        for r in range(16):
            q=((b*16+r)*320+a*16);bg[(ty*16+r)*W+tx*16:(ty*16+r)*W+tx*16+16]=(dec[q:q+16]+bytes(16))[:16]
def planes(px):
    out=[]
    for p in range(4):
        t=bytes((v>>p)&1 for v in px);n=int(t.translate(bytes([48,49])+bytes(254)),2) if t else 0
        out.append(n.to_bytes(len(px)//8,'big'))
    return out
BP=planes(bg);SP=planes(spr);PAGE=0x8000
for p in range(4):
    a=(0x3235+0x800*p)*16;mem[a:a+0x8000]=(BP[p]+bytes(0x8000))[:0x8000]
    a=(0x5235+0x3e8*p)*16;mem[a:a+16000]=(SP[p]+bytes(16000))[:16000]
for o,v in {0x2194:W,0x2198:H,0x2196:W//8,0x21e1:40,0x186d:40,0x21ac:PAGE,0x219c:0,0x219e:PAGE,0x1fb9:5,0x1fbf:0,0x1875:0,0x1871:0,0x557d:0,0x208c:0,0x208e:0,0x209a:0,0x21ae:0,0x140e:0,
  0x2064:0,0x2088:0,0x208a:0,0x2066:0,0x180a:0,0x1814:0,0x1410:0,0x26dd:0,0x5229:0,0x2205:0,0x1f9f:0,0x2190:0,0x2094:0,0x2096:0,0x2098:0,0x206e:0,0x2619:0,0x187d:-1,0x1fc1:0,0x189b:0,0x1899:0,0x13f4:0,0x1897:0,0x26dd:0,0x1847:0,0x1877:0,0x1eb1:0,0x1eb5:0,0x1eaf:0,0x1eb3:0,0x513d:0,0x5587:0,0x5589:0,0x1831:0,0x189f:0,0x18a1:0,0x51af:0,0x1c95:0,0x1eff:0,0x183f:0,0x1841:0,0x13fd:0}.items():p16(o,v)
mem[D+0x558b]=0;mem[D+0x205b]=1;mem[D+0x15d]=0
# ---- VGA
V=[bytearray(0x10000) for _ in range(4)];seq=[0]*8;gc=[0]*16;lat=[0]*4;ix=[0,0]
def vga_reset():
    for p in range(4):V[p][:]=bytes(0x10000);V[p][0:len(BP[p])]=BP[p];V[p][PAGE:PAGE+len(BP[p])]=BP[p]
    seq[2]=15;gc[:]=[0]*16;gc[8]=255
def rd(uc,off,size,_):
    r=0
    for k in range(size):
        a=off+k&0xffff
        lat[0]=V[0][a];lat[1]=V[1][a];lat[2]=V[2][a];lat[3]=V[3][a]
        if gc[5]&8:
            v=255
            for p in range(4):
                if gc[7]>>p&1:v&=lat[p] if gc[2]>>p&1 else ~lat[p]&255
        else:v=lat[gc[4]&3]
        r|=v<<8*k
    return r
def wr(uc,off,size,val,_):
    mode=gc[5]&3;mm=seq[2];bm=gc[8]
    for k in range(size):
        a=off+k&0xffff;v=val>>8*k&255
        if mode==1:
            for p in range(4):
                if mm>>p&1:V[p][a]=lat[p]
            continue
        rot=gc[3]&7;fn=gc[3]>>3&3;w=(v>>rot|v<<8-rot)&255
        for p in range(4):
            if not mm>>p&1:continue
            b=bm
            if mode==0:d=(255 if gc[0]>>p&1 else 0) if gc[1]>>p&1 else w
            elif mode==2:d=255 if v>>p&1 else 0
            else:d=255 if gc[0]>>p&1 else 0;b=bm&w
            if fn==1:d&=lat[p]
            elif fn==2:d|=lat[p]
            elif fn==3:d^=lat[p]
            V[p][a]=d&b|lat[p]&~b&255
def out(uc,port,size,val,_):
    for k in range(size):
        v=val>>8*k&255;q=port+k
        if q==0x3c4:ix[0]=v&7
        elif q==0x3c5:seq[ix[0]]=v
        elif q==0x3ce:ix[1]=v&15
        elif q==0x3cf:gc[ix[1]]=v
def inp(uc,port,size,_):return random.getrandbits(8) if port==0x3da else 0
u=Uc(UC_ARCH_X86,UC_MODE_16);u.mem_map(0,0xa0000);u.mmio_map(0xa0000,0x10000,rd,None,wr,None);u.mem_map(0xb0000,0x60000)
u.hook_add(UC_HOOK_INSN,out,None,1,0,UC_X86_INS_OUT);u.hook_add(UC_HOOK_INSN,inp,None,1,0,UC_X86_INS_IN)
R=u.reg_read;WR=u.reg_write
def w16(o,v):u.mem_write(D+o,struct.pack('<H',v&0xffff))
def r16(o):return struct.unpack('<H',u.mem_read(D+o,2))[0]
def s16(o):v=r16(o);return v-65536 if v>32767 else v
def retf(uc,a,s,_):
    sp=R(UC_X86_REG_SP);ip,cs=struct.unpack('<HH',u.mem_read(C+sp,4));WR(UC_X86_REG_SP,sp+4);WR(UC_X86_REG_CS,cs);WR(UC_X86_REG_IP,ip)
def goto(t):return lambda uc,a,s,_:WR(UC_X86_REG_IP,t)
def hook(o,f):u.hook_add(UC_HOOK_CODE,f,None,C+o,C+o)
hook(0x428f,retf)                                   # sounds
hook(0xd6d7,goto(0xd727));hook(0xd7ef,goto(0xd83f)) # draw sprites even outside the 320x200 view
def call(o,far=False):
    for r,v in((UC_X86_REG_CS,CS),(UC_X86_REG_DS,DS),(UC_X86_REG_ES,0xa000),(UC_X86_REG_SS,CS),(UC_X86_REG_SP,0xfa)):WR(r,v)
    u.mem_write(C+0xfa,struct.pack('<HH',0xfff0,CS));u.emu_start(C+o,C+0xfff0,0,3000000)
    if R(UC_X86_REG_IP)!=0xfff0:raise Exception('routine %04x stopped at %04x'%(o,R(UC_X86_REG_IP)))
REF=[]                                              # where the switching pieces start
def pieces():return [(s16(0x2a0c+10*i),s16(0x2a0e+10*i)) for i in range(24)]
hook(0x4a92,lambda uc,a,s,_:REF.__setitem__(slice(None),pieces()))
ANG=0x1814
def turn():
    a,b=s16(0x2066),s16(0x180a);n=lambda v:v if v+0x4380>=0 else v+0xb400
    w16(ANG,n(a)-n(b))
PART1=[0xe954,0x2615,0xdbf2,0x4fd4,0xd2a2,0xadc,0xd93f,0x2fc9,0x5361,0x1506,0xa28,0xf28,0x2825,0xd546,0x550d,0x5f5a,0x49a4,0x643f,0xd5a9,0x2481,0x45c8,0x65f8,0xb993]
def tick():
    for q in range(0x51bb,0x521b,12):             # 178e: the drawing code frees the slots of projectiles that hit something
        if s16(q+8)==-1:w16(q+8,0)
    for o in PART1:
        if o==0x2fc9:seq[2]=15;gc[5]=0      # 0645: the main loop sets the video card up here
        if o==0x45c8:                          # the direction of the blue shots comes from the drawn pose: use the keys instead
            a=r16(0x2094);l,r,up,dn=(r16(k) for k in(0x1f91,0x1f93,0x1f95,0x1f97))
            w16(0x2094,{(0,0):0x28,(0,-1):0x32,(1,0):0x3c,(-1,0):0x46,(0,1):0x50,(-1,-1):0x48,(-1,1):0x49,(1,-1):0x3e,(1,1):0x3f}[r-l,dn-up]);call(o);w16(0x2094,a)
        else:call(o)
    turn()
    for o in(0xc68e,0xcca6,0xc7c1):call(o)
    for a,b in((0x180a,0x2066),(0x2084,0x207c),(0x2086,0x207e),(0x2080,0x2078),(0x2082,0x207a)):w16(a,r16(b))
    call(0xce6d);call(0x5060);call(0xd67a)
u.mem_write(0,bytes(mem[:0xa0000]));u.mem_write(0xb0000,bytes(mem[0xb0000:0x110000]));vga_reset()
mem_l=0xb943
for q in range(mem_l,0xb9a7,2):w16(q,0xffff)
for q in range(0x5151,0x518d,6):w16(q+4,2)           # ef53: no coins being collected
w16(0x518d,0x400)
for q in range(0x1fd7,0x204f,2):w16(q,0)
for q in range(0x1ec5,0x1ef5,12):w16(q,0xffff)
for q in range(20):u.mem_write(D+0x1cbb+25*q+12,b'\0')
for k in range(4):u.mem_write((0x773d+0x118*k)*16,planes(dec[:320*112])[k])
for q in range(0x2a0c,0x30f6,10):u.mem_write(D+q+9,b'\0')
for q in range(0x5255,0x536d,14):w16(q+12,0)
u.mem_write(0x66d5*16,b'\xff'*13440);w16(0x2057,0);w16(0x21e7,40)   # a solid pose, so the teleport's 177 particles exist
call(0x4196,True);call(0xdd9);BASE=bytes(u.mem_read(0,0xa0000))
allow={1:0xb809,2:0xb807,3:0xb805,4:0xb803}
def solid(x,y):
    if x<0 or y<0 or x>=W:return True
    if y>=H:return False
    a,b=lvl[4+2*((y>>4)*78+(x>>4))],lvl[5+2*((y>>4)*78+(x>>4))]
    if b==3 and a<=4 or a==1 and 4<=b<=6 or a==0 and 1<=b<=6:return False
    return bg[y*W+x]==0 or bg[y*W+x]>=SOL
# TRACE=<run>,<tick> prints every pixel test of that tick, with the original routine that asked
TR=[int(v) for v in os.environ.get('TRACE','-1,-1').split(',')];on=[False]
def entered(uc,a,s,_):
    if on[0]:
        sp=R(UC_X86_REG_SP);print('%04x: solid(%d,%d)'%(struct.unpack('<H',u.mem_read(C+sp,2))[0]-3,s16(0x21ef),s16(0x21f1)),end=' ')
def left(uc,a,s,_):
    if on[0]:print(R(UC_X86_REG_AX)&255)
def swept(uc,a,s,_):
    if on[0]:print('sweep (%d,%d) depth %d at (%d,%d)'%(s16(0x18af),s16(0x18b1),s16(0x18ab),s16(0x21ef),s16(0x21f1)))
if TR[0]>=0:
    hook(0x82da,swept);hook(0x82f7,swept)
    hook(0xf78e,entered)
    for q in range(0xf78e,0xf88f):
        if mem[C+q]==0xc3:hook(q,left)
def line():
    f=[s16(0x2070)&0xffff,s16(0x2072)&0xffff,s16(0x2060),s16(0x2062),s16(0x209a),s16(0x208c),s16(0x208e)]
    f+=[s16(0x2078),s16(0x207a),s16(0x2066),s16(0x2064),s16(0x208a),s16(0x1410)] if f[5] or f[6] else [0]*6
    out=[' '.join(map(str,f))]
    for k in range(10):
        b=0x7613+k*0x698;a=r16(b+12)
        out.append('%d,%d,%d,%d,%d,%d,%d'%(a,s16(b+0x48),s16(b+0x4a),s16(b+0x56),s16(b+0x58),s16(b+0x5c),u.mem_read(D+b+9,1)[0]) if a else '0')
    out.append(','.join(str(s16(0x74d3+8*i+2)) if s16(0x74d3+8*i)!=-1 else '-' for i in range(5)))
    out.append(''.join(str(r16(allow[f])) for f in(1,2,3,4)));# a hidden door (10) counts as still playing: the level scene, not the rules, handles those
    out.append('%d %d '%(r16(0x558d),r16(0x1875))+(' '.join('%d,%d'%(a-c,b-d) for (a,b),(c,d) in zip(pieces(),REF)) if r16(0x1fbf)==5 else ''))
    out.append(str(0 if r16(0x1fbf)==10 else r16(0x1fbf) if r16(0x1fb9)==5 or r16(0x1fbf) not in(0,10) else 9));return '|'.join(out)
fi=open(sys.argv[5],'w');fo=open(sys.argv[6],'w')
sx,sy=struct.unpack_from('<2h',lvl,7962)
for run in range(RUNS):
    random.seed((SEED*1000+LV)*100+run)
    if TR[0]>=0 and run!=TR[0]:continue
    u.mem_write(0,BASE);vga_reset()
    while True:
        x,y=random.randrange(12,W-12),random.randrange(12,H-20)
        if run==0:x,y=sx+15,sy+15;break
        if not any(solid(x+i,y+j) for i in range(-8,9,2) for j in range(-8,9,2)):break
    vx,vy=(0,0) if run==0 else (random.randrange(-150,150),random.randrange(-150,150))
    form=random.choice([f for f in(1,2,3,4) if r16(allow[f])] or [1]) if run%3 else run//3%4+1
    w16(allow[form],1);w16(0x558d,form)
    for o,v in((0x2070,x*32),(0x2072,y*32),(0x2074,x*32),(0x2076,y*32),(0x2060,vx),(0x2062,vy),(0x207c,x),(0x207e,y),(0x5591,x-8),(0x5593,y-8),(0x2084,x),(0x2086,y),(0x1861,1),(0x204f,x-8),(0x2051,y-8)):w16(o,v)
    s='';rows=[];b=0;calm=os.environ.get('CALM')
    if calm:
        w16(0x2060,0);w16(0x2062,0);vx=vy=0
        for f in(1,2,3,4):
            if random.random()<.7:w16(allow[f],1)
    have=''.join(str(r16(allow[f])) for f in(1,2,3,4))
    for t in range(TICKS):
        if random.random()<.1:b=random.choice([0,1,2,1,2,5,6,5,6,4,9,10,8,16,17,18,13,14,20])
        if calm:b=0 if t<45 else random.choice([0,0,0,16,16,1,2,4,8]) if random.random()<.3 else b
        s+=chr(65+b);l,r,up,dn,fi_=b&1,b>>1&1,b>>2&1,b>>4&1,b>>3&1
        for o,v in((0x1f91,l),(0x1f93,r),(0x1f95,up),(0x1f97,dn),(0x26e8,fi_)):w16(o,v)
        if l!=r and r16(0x1fbf)==0:w16(0x1861,65535 if l else 1)     # the original takes this from the drawn pose
        px,py=r16(0x207c),r16(0x207e)
        w16(0x21a4,max(0,min(px-160,W-320)));w16(0x21a6,max(0,min(py-100,H-200)))
        on[0]=[run,t]==TR
        if on[0]:print('row',LV,line())
        try:tick()
        except Exception as e:rows.append('ERROR %s'%e);break
        rows.append(line())
        if r16(0x1fb9)!=5 or r16(0x1fbf) not in(0,3,5):break
    fi.write('%d %d %d %d %d %s %s\n'%(x,y,vx,vy,form,s,have));fo.write('\n'.join(rows)+'\n#\n');fo.flush()
