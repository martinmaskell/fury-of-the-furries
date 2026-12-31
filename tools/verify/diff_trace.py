"""python tools/verify/diff_trace.py <inputs> <original> <port>   first difference of every run"""
import sys
I=open(sys.argv[1]).read().split('\n');A,B=[[r.strip('\n').split('\n') for r in open(f).read().split('#\n')[:-1]] for f in sys.argv[2:4]]
N='x y vx vy swim rope hook ax ay angle length spin bends'.split();same=ticks=bad=0
for i,(a,b) in enumerate(zip(A,B)):
    d=next((t for t in range(max(len(a),len(b))) if t>=len(a) or t>=len(b) or a[t]!=b[t]),None)
    ticks+=len(a) if d is None else d
    if d is None:same+=1;continue
    bad+=1
    if bad>int((sys.argv+['']*2)[4] or 6):continue
    q=I[i].split(' ');print('run %d form %s tick %d/%d inputs …%s'%(i,q[4],d,len(a),q[5][max(0,d-8):d+1]))
    if d>=len(a) or d>=len(b):print('   ended early:',('original' if d>=len(a) else 'port'),(a+b)[-1][-6:]);continue
    x,y=a[d].split('|'),b[d].split('|')
    if a[d].startswith('ERROR'):print('  ',a[d]);continue
    for k,(p,r) in enumerate(zip(x,y)):
        if p!=r:
            if k==0:print('   player',' '.join('%s:%s/%s'%(n,s,t) if s!=t else '%s=%s'%(n,s) for n,s,t in zip(N,p.split(),r.split())))
            else:print('   %s original %s  port %s'%('sprite %d'%(k-1) if k<11 else ['water','allowed','switching','state'][k-11],p,r))
print('%d of %d runs identical, %d identical ticks'%(same,len(A),ticks))
