"""Art for one or more worlds, made from the original pictures.      needs: pip install pillow numpy scipy, and tools/convert_levels.py 1 2 ... 10 run first
  python tools/build_world.py [world...]              everything: tiles, objects, atlas (no worlds = all of them)
  python tools/build_world.py --atlas [world...]      only puts the game's atlas together again, after tiles.png was redrawn
Worlds: desert pyramid lagoon forest ending factory village mountain castle machine.
Writes game/assets/<world>/tiles.png and objects_?.png (these two are for artists to redraw), and from them atlas.png and wet_N.png, which the game loads.
Pictures listed in tools/redrawn.txt came back from an artist and are never overwritten."""
import os,sys,glob,struct,subprocess,tempfile,collections,json
ARGS=[a for a in sys.argv[1:] if a[0]!='-'];FLAGS=[a for a in sys.argv[1:] if a[0]=='-'];sys.argv=sys.argv[:1]
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import convert as c, numpy as np
from PIL import Image
from scipy import ndimage
WORLDS=['desert','pyramid','lagoon','forest','ending','factory','village','mountain','castle','machine']      # numbered as the original numbers its files
AIR=[(7,),(6,),(6,),(6,),(1,13),(7,),(10,),(7,),(6,),(6,)]          # colours that mean "nothing here": the backdrop shows through
K=6;GUT=8;CELL=16*K+2*GUT
KEEP=set(open('tools/redrawn.txt').read().split()) if os.path.exists('tools/redrawn.txt') else set()
class World:
    def __init__(s,name):
        s.name=name;s.n=WORLDS.index(name)+1;s.air=AIR[s.n-1];s.out='game/assets/%s/'%name;s.old='game/assets/original/%s_'%name
        os.makedirs(s.out,exist_ok=True)
        if '--atlas' in FLAGS:      # everything it needs is in the game's own data
            s.dec=np.fromfile('game/data/decor%02d.bin'%s.n,np.uint8).reshape(-1,320)
            s.pal=np.array([[int(q[k:k+2],16) for k in(1,3,5)] for q in json.load(open('game/data/world_%s.json'%name))['colours']],np.uint8)
        else:s.dec,s.pal=s.sheet('source/dec/decor%02d.lbm'%s.n)
        s.dec=np.vstack([s.dec,np.zeros((400,320),np.uint8)])[:400]
        s.levels={}
        for f in glob.glob('game/data/levels/level*.bin'):
            o=open(f,'rb').read()
            if struct.unpack_from('<H',o,7960)[0]+1==s.n:s.levels[int(os.path.basename(f)[5:-4])]=o
    def sheet(s,f):
        w,h,r,p=c.lbm(f);return np.array([list(x[:320]) for x in r],np.uint8),np.array(list(p[:768])+[0]*(768-len(p[:768])),np.uint8).reshape(256,3)
    def tiles_of(s,o):
        w,h=struct.unpack_from('<2H',o);t=np.frombuffer(o,np.uint8,78*h*2,4).reshape(h,78,2)[:,:w].astype(int);return t
    def draw(s,o):
        t=s.tiles_of(o);h,w=t.shape[:2];cells=s.dec.reshape(25,16,20,16).transpose(0,2,1,3)
        return cells[np.minimum(t[...,1],24),np.minimum(t[...,0],19)].transpose(0,2,1,3).reshape(h*16,w*16)
    def pools(s,o):return [struct.unpack_from('<4h',o,p+8*k) for p in(7998,25378) for k in range(5) if struct.unpack_from('<h',o,p+8*k)[0]!=-1]
    def survey(s):
        """for every tile: its most usual neighbours, and which of its pixels are open air (part of a big empty area, not just shading)"""
        near=collections.defaultdict(collections.Counter);votes=np.zeros((400,320));seen=np.zeros((25,20))
        for o in s.levels.values():
            t=s.tiles_of(o);h,w=t.shape[:2];px=s.draw(o);a=np.isin(px,s.air);lab,n=ndimage.label(a);size=np.bincount(lab.ravel());size[0]=0;big=size[lab]>=60
            for y in range(h):
                for x in range(w):
                    q=tuple(t[y,x])
                    if q[0]>19 or q[1]>24:continue
                    votes[q[1]*16:q[1]*16+16,q[0]*16:q[0]*16+16]+=big[y*16:y*16+16,x*16:x*16+16];seen[q[1],q[0]]+=1
                    near[q][tuple(tuple(t[min(max(y+j,0),h-1),min(max(x+i,0),w-1)]) for j in(-1,0,1) for i in(-1,0,1))]+=1
        many=seen.repeat(16,0).repeat(16,1);clear=np.where(many>0,votes*2>=np.maximum(many,1),np.isin(s.dec,s.air))
        return near,clear&np.isin(s.dec,s.air),seen
def esrgan(jobs):      # name -> RGB array; returns 4 times bigger
    out={}
    with tempfile.TemporaryDirectory() as d:
        os.makedirs(d+'/o')
        for kind,model in(('c','realesrgan-x4plus-anime'),('a','realesr-animevideov3')):      # colours with the good model, outlines with the quick one
            os.makedirs(d+'/i'+kind)
            for n,i in jobs.items():
                if n[0]==kind:Image.fromarray(i).save(d+'/i%s/%s.png'%(kind,n))
            subprocess.run([os.path.abspath('tools/upscale/realesrgan/realesrgan-ncnn-vulkan.exe'),'-i',d+'/i'+kind,'-o',d+'/o','-n',model,'-s','4'],check=True,capture_output=True)
        for n in jobs:out[n]=np.array(Image.open(d+'/o/%s.png'%n).convert('RGB'))
    return out
def grown(patch,back,P=8):      # RGBA pieces of any size -> 6 times bigger, all in a few big sheets
    names=sorted(patch,key=lambda n:-patch[n].shape[0]);sheets={};where={};x=y=row=0;k=0;W=1600
    boxes=[]
    for n in names:
        h,w=patch[n].shape[:2]
        if x+w+2*P>W:x=0;y+=row;row=0
        if y+h+2*P>1600:k+=1;x=y=row=0
        where[n]=(k,x,y);x+=w+2*P;row=max(row,h+2*P)
    for q in range(k+1):
        rgb=np.zeros((1600,W,3),np.uint8);rgb[:]=back;al=np.zeros((1600,W,3),np.uint8)
        for n in names:
            if where[n][0]!=q:continue
            _,x,y=where[n];i=np.pad(patch[n],((P,P),(P,P),(0,0)),'edge');h,w=i.shape[:2]
            if P:i[:P,:,3]*=0;i[-P:,:,3]*=0;i[:,:P,3]*=0;i[:,-P:,3]*=0
            rgb[y:y+h,x:x+w]=i[...,:3];al[y:y+h,x:x+w]=i[...,3:]
        used=max(where[n][2]+patch[n].shape[0]+2*P for n in names if where[n][0]==q);sheets['c%d'%q]=rgb[:used];sheets['a%d'%q]=al[:used]
    big=esrgan(sheets);out={}
    for n in names:
        q,x,y=where[n];h,w=patch[n].shape[:2];cut=lambda s:Image.fromarray(big[s][(y+P)*4:(y+P+h)*4,(x+P)*4:(x+P+w)*4]).resize((w*K,h*K),Image.LANCZOS)
        a=np.array(cut('a%d'%q).convert('L')).astype(int)
        a=np.full_like(a,255) if patch[n][...,3].min()==255 else np.clip((a-50)*255//155,0,255)
        out[n]=np.dstack([np.array(cut('c%d'%q)),a.astype(np.uint8)])
    return out
def make_tiles(w):
    near,clear,seen=w.survey();cells=w.dec.reshape(25,16,20,16).transpose(0,2,1,3);cc=clear.reshape(25,16,20,16).transpose(0,2,1,3);jobs={}
    for b in range(25):
        for a in range(20):
            if (a,b) in near and not(a==0 and b<=6):n=near[a,b].most_common(1)[0][0]
            else:n=((a,b),)*9 if a or b>6 else (None,)*4+((a,b),)+(None,)*4      # coins, lives and clocks stand alone
            px=np.zeros((48,48),np.uint8);px[:]=w.air[0];cl=np.ones((48,48),bool)
            for i,q in enumerate(n):
                if q is None or q[0]>19 or q[1]>24:continue
                y,x=i//3*16,i%3*16;px[y:y+16,x:x+16]=cells[q[1],q[0]];cl[y:y+16,x:x+16]=cc[q[1],q[0]]
            jobs['%d_%d'%(a,b)]=np.dstack([w.pal[px],np.where(cl,0,255).astype(np.uint8)])
    big=grown(jobs,w.pal[w.air[0]],0);out=np.zeros((400*K,320*K,4),np.uint8)
    for n,i in big.items():
        a,b=map(int,n.split('_'));out[b*96:b*96+96,a*96:a*96+96]=i[96:192,96:192]
    # each cell keeps what the original has: solid where it is solid right up to the border, empty where it is empty
    old=np.where(clear,0,255).astype(np.uint8);Image.fromarray(np.dstack([w.pal[w.dec],old])).save(w.old+'tiles.png')
    if w.name+'/tiles.png' in KEEP:print('kept the redrawn',w.name+'/tiles.png')
    else:Image.fromarray(tidy(out,old>0)).save(w.out+'tiles.png')
def tidy(t,old):
    k=t.shape[1]//320;c_=16*k;t=t.copy()
    for b in range(25):
        for a in range(20):
            o=old[b*16:b*16+16,a*16:a*16+16];q=t[b*c_:b*c_+c_,a*c_:a*c_+c_]
            near=ndimage.binary_dilation(o,np.ones((3,3)));q[~near.repeat(k,0).repeat(k,1)]=0
            if o.all():q[...,3]=255
            for turn in range(4):
                v=np.rot90(q,turn);e=np.rot90(o,turn)[0].repeat(k);i=k//2
                for d in range(i):
                    m=e&(v[d,:,3]<v[i,:,3]);v[d,m]=v[i,m]
    return t
def frames(w,s):      # every picture the world's levels use from this sprite sheet: box -> is there a mask below it?
    got={}
    for o in w.levels.values():
        if 'ab'[struct.unpack_from('<H',o,25484)[0]==1]!=s:continue
        for k in range(10):
            p=8318+k*1688;mask=struct.unpack_from('<h',o,p+4)[0]
            for j in range(10):
                for m in range(10):
                    l,t,r,b=struct.unpack_from('<4h',o,p+108+j*158+70+m*8)
                    if l!=-1 and r-l>7 and b>=t and t<400 and r<=327:got[(l,t,r-l-7,b-t+1)]=mask!=0
    return got
def object_frames(w,s):
    if '--atlas' in FLAGS:px,pal=np.fromfile('game/data/spr%02d%s.bin'%(w.n,s),np.uint8).reshape(-1,320),w.pal      # only the shapes matter here
    else:px,pal=w.sheet('source/spr/spr%02d%s.lbm'%(w.n,s))
    px=np.vstack([px,np.zeros((800,320),np.uint8)]);out={}
    wet={o[25428] for o in w.levels.values() if w.pools(o)}
    for (l,t,W,H),mask in frames(w,s).items():
        p=px[t:t+H,l:l+W]
        if mask:al=px[t+H:t+2*H,l:l+W]!=0
        else:
            al=p!=w.air[0];edge=np.concatenate([p[0],p[-1],p[:,0],p[:,-1]])
            for v in wet:                                          # a picture painted on water: let the game's own water show
                if (edge==v).mean()>.3:al&=p!=v
        out[l,t,W,H]=(p,al,mask,pal)
    return out
def make_objects(w,s):
    fr=object_frames(w,s);old=np.zeros((400,320,4),np.uint8);big=np.zeros((400*K,320*K,4),np.uint8);jobs={}
    for (l,t,W,H),(p,al,mask,pal) in fr.items():
        i=np.dstack([pal[p],np.where(al,255,0).astype(np.uint8)]);jobs['%d_%d_%d_%d'%(l,t,W,H)]=i;h=min(H,400-t);old[t:t+h,l:l+W]=i[:h]
    Image.fromarray(old).save(w.old+'objects_%s.png'%s)
    if '%s/objects_%s.png'%(w.name,s) in KEEP or not jobs:
        if not os.path.exists(w.out+'objects_%s.png'%s):Image.fromarray(big).save(w.out+'objects_%s.png'%s)
        return
    for n,i in grown(jobs,w.pal[w.air[0]]).items():
        l,t,W,H=map(int,n.split('_'));h=min(H,400-t)*K;big[t*K:t*K+h,l*K:l*K+W*K]=i[:h]
    if w.name=='ending' and s=='b':      # the credits: letters five pixels high, smoothed from their own shapes because the enlarger garbles them
        for (l,t,W,H),(p,al,mask,pal) in fr.items():
            if t>32:continue
            if H==32:big[t*K:(t+H)*K,l*K:(l+W)*K]=0;continue      # a joke the 1993 game cut out with the wrong mask, so it only ever showed as green specks
            ink=(al&(p!=0)&(p!=1)).astype(np.uint8)*255;g=ndimage.gaussian_filter(np.array(Image.fromarray(ink).resize((W*K,H*K),0)).astype(float),1.9)
            green=pal[int(np.bincount(p[ink>0]).argmax())];c=np.array((22,112,18) if green[1]>green[0]+40 else (52,74,96))
            big[t*K:(t+H)*K,l*K:(l+W)*K]=np.dstack([np.broadcast_to(c,(H*K,W*K,3)),np.clip((g-96)*5,0,255)]).astype(np.uint8)
    Image.fromarray(big).save(w.out+'objects_%s.png'%s)
def same_blocks(w,t):      # things that move but look exactly like a wall tile keep doing so: that is how they hide
    cells={w.dec[b*16:b*16+16,a*16:a*16+16].tobytes():(a,b) for b in range(24,2,-1) for a in range(19,-1,-1) if a or b>6};n=0
    for s in 'ab':
        f=w.out+'objects_%s.png'%s
        if not os.path.exists(f):continue
        o=np.array(Image.open(f).convert('RGBA'));k=o.shape[1]//320
        if o.shape[0]<400*k:continue
        for (l,tt,W,H),(p,al,mask,pal) in object_frames(w,s).items():
            if not (al.all() or not mask) or tt+H>400:continue
            for y in range(0,H-15,16):
                for x in range(0,W-15,16):
                    q=cells.get(p[y:y+16,x:x+16].tobytes())
                    if q is None or len(set(p[y:y+16,x:x+16].ravel()))<3:continue
                    a,b=q;g=Image.fromarray(t[b*96:b*96+96,a*96:a*96+96]);n+=1
                    o[(tt+y)*k:(tt+y+16)*k,(l+x)*k:(l+x+16)*k]=np.array(g.resize((16*k,16*k),Image.LANCZOS) if k!=K else g)
        Image.fromarray(o).save(f)
    return n
def atlas(w):      # the game's own version: every cell gets a border of its own edge colours, so nothing bleeds in from the next cell
    t=np.array(Image.open(w.out+'tiles.png').convert('RGBA').resize((1920,2400),Image.LANCZOS))
    old=np.array(Image.open(w.old+'tiles.png').convert('RGBA'));own=t[23*96:24*96,:7*96,3].copy();t=tidy(t,old[...,3]>0);n=same_blocks(w,t)
    if w.name=='village':t[23*96:24*96,:7*96,3]=own      # specks in the earth: their black squares are see-through, so the backdrop has no boxes on it
    for b in range(25):
        for a in range(20):      # plain walls stay perfectly plain, or their edges would show as a grid
            if (w.name,a,b)==('forest',5,3):continue      # the inside of the pale tree tops: a leaf texture made to repeat without a seam
            m=w.dec[b*16:b*16+16,a*16:a*16+16];q=t[b*96:b*96+96,a*96:a*96+96]
            if (m==m[0,0]).all() and q[...,3].min()>250:q[...,:3]=np.median(q[16:80,16:80,:3],(0,1))
    if w.name!='ending':
        for b in range(1,7):      # coins, lives and clocks stand alone: whatever wall colour they were drawn on comes off
            m=w.dec[b*16:b*16+16,:16];lab,_=ndimage.label(np.pad(m==m[0,0],1,constant_values=True));m=(lab==lab[0,0])[1:-1,1:-1]
            e=np.pad(np.where(m,255,0).astype(np.uint8),2,'edge');h=np.array(Image.fromarray(e).resize((120,120),Image.BICUBIC))[12:108,12:108].astype(int)
            t[b*96:b*96+96,:96,3]=np.clip(t[b*96:b*96+96,:96,3].astype(int)-h,0,255)
    def pad(t,only=None):
        o=np.zeros((25*CELL,20*CELL,4),np.uint8)
        for b in range(25):
            for a in range(20):
                if only is None or only[b,a]:o[b*CELL:b*CELL+CELL,a*CELL:a*CELL+CELL]=np.pad(t[b*96:b*96+96,a*96:a*96+96],((GUT,GUT),(GUT,GUT),(0,0)),'edge')
        return Image.fromarray(o)
    pad(t).save(w.out+'atlas.png');wets={}
    for f in glob.glob(w.out+'wet_*.png'):os.remove(f)
    for v in sorted({o[25428] for o in w.levels.values() if w.pools(o)}):      # the same tiles with the water taken out: used inside pools, where the game draws the water
        m=w.dec==v;lab,_=ndimage.label(m);size=np.bincount(lab.ravel());size[0]=0;m&=size[lab]>=6
        used=m.reshape(25,16,20,16).any((1,3));q=t.copy();hole=np.array(Image.fromarray(np.where(m,255,0).astype(np.uint8)).resize((1920,2400),Image.BICUBIC)).astype(int)
        for b in range(25):
            for a in range(20):      # enlarged cell by cell, so holes reach the cell's border
                if used[b,a]:
                    e=np.pad(np.where(m[b*16:b*16+16,a*16:a*16+16],255,0).astype(np.uint8),2,'edge');hole[b*96:b*96+96,a*96:a*96+96]=np.array(Image.fromarray(e).resize((120,120),Image.BICUBIC))[12:108,12:108]
        q[...,3]=np.clip(q[...,3].astype(int)-hole,0,255);pad(q,used).save(w.out+'wet_%d.png'%v)
        o=old.copy();o[m]=0;Image.fromarray(o).save(w.old+'wet_%d.png'%v);wets[str(v)]=[int(a+20*b) for b in range(25) for a in range(20) if used[b,a]]
    flat={str(a+20*b):int(w.dec[b*16,a*16]) for b in range(25) for a in range(20) if (w.dec[b*16:b*16+16,a*16:a*16+16]==w.dec[b*16,a*16]).all()}
    json.dump({'number':w.n,'flat':flat,'air':'#%02x%02x%02x'%tuple(w.pal[w.air[0]]),'empty':bool((old[:16,:16,3]==0).all()),'colours':['#%02x%02x%02x'%tuple(p) for p in w.pal[:16]],'wet':wets},open('game/data/world_%s.json'%w.name,'w'),indent=0)
    print(w.name,'atlas,',n,'hidden block cells, water colours',list(wets))
if __name__=='__main__':
    for name in ARGS or WORLDS:
        w=World(name)
        if '--atlas' not in FLAGS:
            make_tiles(w)
            for s in 'ab':make_objects(w,s)
        atlas(w)
