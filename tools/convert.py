"""Readers for the original game's files (pictures, levels), used by the other tools.
Run by itself it writes the sounds:  python tools/convert.py      from the project root -> game/assets/sfx"""
import sys,struct,zlib,json,glob,os,wave
SRC='source'
NONE=65535
def png(path,w,h,rows,pal=None):
    """pal None -> RGBA rows, else 8-bit indexed"""
    raw=b''.join(b'\0'+bytes(r) for r in rows)
    c=lambda t,d:struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))
    b=b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',w,h,8,3 if pal else 6,0,0,0))
    if pal:b+=c(b'PLTE',(pal+bytes(768))[:768])
    open(path,'wb').write(b+c(b'IDAT',zlib.compress(raw))+c(b'IEND',b''))
def lbm(f):
    d=open(f,'rb').read();i=12;ch={}
    while i+8<=len(d):
        n=struct.unpack('>I',d[i+4:i+8])[0];ch.setdefault(d[i:i+4],d[i+8:i+8+n]);i+=8+n+(n&1)
    w,h,_,_,pl,mask,comp=struct.unpack('>HHhhBBB',ch[b'BMHD'][:11]);b=ch[b'BODY']
    if comp:
        o=bytearray();i=0
        while i<len(b):
            c=b[i];i+=1
            if c<128:o+=b[i:i+c+1];i+=c+1
            elif c>128:o+=b[i:i+1]*(257-c);i+=1
        b=o
    rb=((w+15)//16)*2;s=rb*(pl+(mask==1));rows=[]
    for y in range(h):
        r=bytearray(w)
        for p in range(pl):
            q=b[y*s+p*rb:y*s+(p+1)*rb]
            for x in range(w):
                if x>>3<len(q) and q[x>>3]>>(7-(x&7))&1:r[x]|=1<<p
        rows.append(r)
    return w,h,rows,ch[b'CMAP']
def unrle(d):
    i=4;o=bytearray()
    while i+2<=len(d):
        n=struct.unpack_from('<H',d,i)[0];i+=2
        if n==0:break
        if n<0x7d00:o+=d[i:i+n];i+=n
        else:o+=d[i:i+1]*(n-0x7d00);i+=1
    return bytes(o)+bytes(25518-len(o))
def level(n):
    o=unrle(open(f'{SRC}/dat/data{n:02d}.bin','rb').read())
    q=lambda p,k:list(struct.unpack_from(f'<{k}H',o,p))
    reg=lambda p,k,m=4:[v for v in (q(p+i*m*2,m) for i in range(k)) if v[0]!=NONE and any(v)]
    w,h=q(0,2);L=dict(level=n,w=w,h=h,tiles=[[o[4+2*(y*78+x)],o[5+2*(y*78+x)]] for y in range(h) for x in range(w)],
      dec=q(7960,1)[0]+1,start=q(7962,2),solid_index=q(7966,1)[0],exits=reg(7968,5,3),water=reg(7998,5),teleports=reg(8038,5),
      danger=reg(8158,20),blue_green_red_yellow=q(25198,4),time=q(25430,1)[0],sheet='ab'[q(25484,1)[0]==1],sprites=[])
    for k in range(10):
        p=8318+k*1688
        if not q(p+12,1)[0]:continue
        st=[]
        for j in range(10):
            t=p+108+j*158;fr=[q(t+70+8*m,4) for m in range(10)]
            st.append(dict(pos=q(t,2),dest=q(t+4,1)[0],speed=q(t+6,1)[0],move=o[t+8],gravity=o[t+10],frames=[f for f in fr if any(f) and NONE not in f],
              anim_speed=q(t+150,1)[0],cycle=q(t+152,1)[0],count=o[t+154],next=o[t+155]))
        L['sprites'].append(dict(layer=o[p],kills=o[p+1],mask=q(p+4,1)[0],strength=q(p+8,1)[0],fire=q(p+104,2),states=st))
    return L
def rgba(idx,pal,a=255):return bytes(pal[idx*3:idx*3+3])+bytes([a])
if __name__=='__main__':
    os.makedirs('game/assets/sfx',exist_ok=True)
    for f in glob.glob(f'{SRC}/snd/*.iff'):
        d=open(f,'rb').read();i=12;ch={}
        while i+8<=len(d):
            n=struct.unpack('>I',d[i+4:i+8])[0];ch[d[i:i+4]]=d[i+8:i+8+n];i+=8+n+(n&1)
        if b'COMM' not in ch:print('skipped, not a sound:',f);continue
        e,m=struct.unpack('>HQ',ch[b'COMM'][8:18]);rate=int(m/2**(63-(e-16383)))
        o=wave.open(f'game/assets/sfx/{os.path.basename(f)[:-4]}.wav','wb');o.setnchannels(1);o.setsampwidth(1);o.setframerate(rate)
        o.writeframes(bytes((v+128)&255 for v in ch[b'SSND'][8:]));o.close()
    print('sounds written')
