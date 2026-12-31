"""Plays the original .kmd songs through the original music driver (code from fury.exe, in a CPU
emulator), records every AdLib register write, and renders them to looping OGG files.
needs: pip install unicorn numpy soundfile ziglang     usage: python tools/music/convert_music.py [song ...]"""
import sys,os,struct,glob,subprocess,tempfile,json
import numpy as np,soundfile as sf
from unicorn import *;from unicorn.x86_const import *
R=os.path.abspath(os.path.join(os.path.dirname(__file__),'../..'));os.chdir(R)
SEG=0x7f76;STK=0x9e00
def record(path,maxt=50*60*12):
    mem=bytearray(open('tools/verify/fury_loaded.mem','rb').read());mem+=bytes(0x110000-len(mem))
    data=open(path,'rb').read();u=Uc(UC_ARCH_X86,UC_MODE_16);u.mem_map(0,0x110000);u.mem_write(0,bytes(mem))
    st=dict(pos=0,reg=0,t=0);ev=[]
    def intr(uc,n,_):
        ah=uc.reg_read(UC_X86_REG_AX)>>8;fl=uc.reg_read(UC_X86_REG_EFLAGS)&~1
        if n!=0x21:raise RuntimeError(hex(n))
        if ah==0x3d:uc.reg_write(UC_X86_REG_AX,5);st['pos']=0
        elif ah==0x3f:
            c=uc.reg_read(UC_X86_REG_CX);b=data[st['pos']:st['pos']+c];st['pos']+=len(b)
            uc.mem_write(uc.reg_read(UC_X86_REG_DS)*16+uc.reg_read(UC_X86_REG_DX),b) if b else None
            uc.reg_write(UC_X86_REG_AX,len(b))
        uc.reg_write(UC_X86_REG_EFLAGS,fl)
    def out(uc,port,size,val,_):
        if port==0x388:st['reg']=val&255
        elif port==0x389:ev.append((st['t'],st['reg'],val&255))
    u.hook_add(UC_HOOK_INTR,intr);u.hook_add(UC_HOOK_INSN,out,None,1,0,UC_X86_INS_OUT)
    u.hook_add(UC_HOOK_INSN,lambda uc,p,s,d:0,None,1,0,UC_X86_INS_IN)
    def call(o):
        for r,v in((UC_X86_REG_CS,SEG),(UC_X86_REG_DS,0x1aaa),(UC_X86_REG_DX,0),(UC_X86_REG_SS,STK),(UC_X86_REG_SP,0x1f00)):u.reg_write(r,v)
        u.mem_write(STK*16+0x1f00,struct.pack('<HH',0xfff0,0));u.emu_start(SEG*16+o,0xfff0,0,3000000)
    call(0x32c9);call(0x33cc)
    starts=[0];last=None
    for t in range(maxt):
        st['t']=t;call(0x32bf)
        g=u.mem_read(SEG*16+0x8a,0x14);pos=(g[3],g[18])      # order position, row
        if last and pos<last:starts.append(t)                 # the song went back: a loop
        last=pos
        if len(starts)==4:break
    return ev,starts,t
def convert(path):
    name=os.path.basename(path)[:-4].lower();ev,s,end=record(path)
    if len(s)<4:return name,'NO LOOP FOUND',s,end
    part=lambda a,b:[(t-a,r,v) for t,r,v in ev if a<=t<b]
    same=part(s[1],s[2])==part(s[2],s[3]) and s[2]-s[1]==s[3]-s[2]
    with tempfile.TemporaryDirectory() as d:
        e,o=os.path.join(d,'e'),os.path.join(d,'o')
        open(e,'wb').write(b''.join(struct.pack('<IBBH',t,r,v,0) for t,r,v in ev if t<s[2]))
        subprocess.run([os.path.join('tools','music','render.exe'),e,o,str(s[2])],check=True)
        x=np.fromfile(o,'<i2').astype(np.float32)/32768
    peak=float(abs(x).max());rms=float(np.sqrt((x*x).mean()));x*=0.89/peak
    with sf.SoundFile('game/assets/music/%s.ogg'%name,'w',44100,1,format='OGG',subtype='VORBIS') as f:
        for i in range(0,len(x),4096):f.write(x[i:i+4096])
    return name,dict(loop=s[1]/50,length=s[2]/50),'loops repeat exactly' if same else 'LOOPS DIFFER','peak %.3f rms %.3f'%(peak,rms),s
if __name__=='__main__':
    from concurrent.futures import ProcessPoolExecutor
    want=sys.argv[1:];files=[f for f in sorted(glob.glob('source/kmd/*.kmd')) if not want or os.path.basename(f)[:-4].lower() in want]
    with ProcessPoolExecutor(max(1,min(6,(os.cpu_count() or 2)//2))) as ex:
        loops=json.load(open('game/data/music.json')) if os.path.exists('game/data/music.json') else {}
        for r in ex.map(convert,files):
            print(*r,flush=True)
            if isinstance(r[1],dict):loops[r[0]]=r[1]['loop']
    json.dump(loops,open('game/data/music.json','w'),indent=1,sort_keys=True)   # seconds to jump back to
