"""Makes what is seen left and right of the big moments on wide screens: the scenery at the frame's edge carried outward,
softer and darker the further out.  python tools/build_sides.py   -> game/assets/scenes/<name>_sides.png (1440x600, the frame in the middle)"""
import numpy as np
from PIL import Image,ImageFilter
H,FW,W=600,624,1440
for n in('game_over','world_complete','victory'):
    s=Image.open('game/assets/scenes/%s.png'%n).convert('RGB');c,r=s.width//4,s.height//4
    f=[np.asarray(s.crop((k%4*c,k//4*r,k%4*c+c,k//4*r+r)).resize((FW,H),Image.LANCZOS)) for k in range(16)]
    still=np.median(np.stack(f),axis=0).astype(np.uint8)              # whatever moves drops out
    p=(W-FW)//2;out=np.zeros((H,W,3));out[:,p:p+FW]=still;d=np.arange(1,p+1);k=np.clip(d/14,0,1)[None,:,None]
    for edge,cols in((still[:,:12],p-d),(still[:,::-1][:,:12],p+FW-1+d)):          # only the outermost 12 columns: no Furry or tower in them
        band=np.repeat(edge.astype(float).mean(1)[:,None],p,1);near=edge[:,np.minimum(d-1,11)].astype(float)
        soft=[np.asarray(Image.fromarray(band.clip(0,255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(q))).astype(float) for q in(4,14,30)]
        t=(d/p)[None,:,None];a=np.clip(t/0.3,0,1);b=np.clip((t-0.3)/0.7,0,1);far=(soft[0]*(1-a)+soft[1]*a)*(1-b)+soft[2]*b
        out[:,cols]=(near*(1-k)+far*k)*(1-0.6*t)
    Image.fromarray(out.clip(0,255).astype(np.uint8)).save('game/assets/scenes/%s_sides.png'%n)
