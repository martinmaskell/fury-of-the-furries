"""Original menu pictures -> game/assets/original/menu (exact pixels) and game/data/menu_font.json.  Run from the project root."""
import sys,os,json;sys.path.insert(0,'tools');sys.argv=sys.argv[:1]
from convert import lbm,png,rgba
O='game/assets/original/menu/';os.makedirs(O,exist_ok=True)
def pic(n):
    w,h,r,p=lbm('source/pic/%s.lbm'%n);return w,h,r,(p+bytes(768))[:768]
def save(n,r,p,x,y,w,h,clear=lambda x,y,i:False):
    png(O+n+'.png',w,h,[b''.join(rgba(r[b][a],p,0 if clear(a,b,r[b][a]) else 255) for a in range(x,x+w)) for b in range(y,y+h)])
def outside(r,p,x,y,w,h):
    """black that is connected to the edge = background; black inside a character stays"""
    blk=lambda a,b:max(p[r[b][a]*3:r[b][a]*3+3])<9
    todo=[(a,b) for a in range(x,x+w) for b in range(y,y+h) if (a in(x,x+w-1) or b in(y,y+h-1)) and blk(a,b)];s=set(todo)
    while todo:
        a,b=todo.pop()
        for c,d in((a+1,b),(a-1,b),(a,b+1),(a,b-1)):
            if x<=c<x+w and y<=d<y+h and (c,d) not in s and blk(c,d):s.add((c,d));todo.append((c,d))
    return s
w,h,T,tp=pic('tinies');save('title',T,tp,0,0,w,h)
w,h,Z,zp=pic('zoom')                                        # last frame: the logo over the castle; what differs from the title is the logo
L=[[0]*132 for _ in range(72)]
best=min(((sum(tp[T[y+dy][x+dx]*3:T[y+dy][x+dx]*3+3]!=zp[Z[72+y][132+x]*3:Z[72+y][132+x]*3+3] for y in range(72) for x in range(132)),dx,dy) for dx in range(92,108) for dy in range(8,20)))
print('logo differs from the title in %d of %d pixels at %d,%d'%(best[0],132*72,best[1],best[2]));_,dx,dy=best
save('logo',Z,zp,132,72,132,72,lambda x,y,i:tp[T[y-72+dy][x-132+dx]*3:T[y-72+dy][x-132+dx]*3+3]==zp[i*3:i*3+3])
save('logo_scene',Z,zp,132,72,132,72)
w,h,F,fp=pic('font')
save('font',F,fp,0,0,320,30,lambda x,y,i:i==0)
s=outside(F,fp,0,32,56,48);save('cursor',F,fp,0,32,56,48,lambda x,y,i:(x,y) in s)
s=outside(F,fp,88,32,16,20);save('glove',F,fp,88,32,16,20,lambda x,y,i:(x,y) in s)
for n,src in(('music','musique'),('sounds','sons')):
    w,h,r,p=pic(src);s=outside(r,p,0,0,w,140);save(n,r,p,0,0,w,140,lambda x,y,i:(x,y) in s)
m=open('tools/verify/fury_loaded.mem','rb').read()[0x1aaa0+0x175:][:128]
json.dump({chr(i):m[i] for i in range(32,127) if m[i]!=26},open('game/data/menu_font.json','w'))
