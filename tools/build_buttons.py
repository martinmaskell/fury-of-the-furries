"""Draws the controller button pictures: game/assets/buttons/<xbox|playstation|nintendo>_<south|west|east>.png
usage: python tools/build_buttons.py   (from the project root)"""
import os
from PIL import Image,ImageDraw,ImageFont
Z=4;N=96*Z;OUT='game/assets/buttons/';os.makedirs(OUT,exist_ok=True)
font=ImageFont.truetype('game/assets/fonts/LuckiestGuy.ttf',62*Z)
EDGE=(33,13,31,255)
def disc(face,light):
    i=Image.new('RGBA',(N,N));d=ImageDraw.Draw(i);p=lambda r,c,dy=0:d.ellipse((N/2-r*Z,N/2-r*Z+dy*Z,N/2+r*Z,N/2+r*Z+dy*Z),fill=c)
    p(47,EDGE);p(41,tuple(int(c*.62) for c in face)+(255,));p(39,face+(255,),-2)
    g=Image.new('RGBA',(N,N));ImageDraw.Draw(g).ellipse((N/2-29*Z,N/2-37*Z,N/2+29*Z,N/2-3*Z),fill=(255,255,255,light));return Image.alpha_composite(i,g)
def letter(face,t,light=60):
    i=disc(face,light);d=ImageDraw.Draw(i);d.text((N/2,N/2+3*Z),t,font=font,anchor='mm',fill='white',stroke_width=4*Z,stroke_fill=EDGE);return i
def shape(kind,col):
    i=disc((52,54,74),34);d=ImageDraw.Draw(i);c=N/2;r=20*Z
    for w,f in((15*Z,EDGE),(8*Z,col)):
        if kind=='cross':
            for s in(1,-1):
                a,b=(c-r*.9,c-s*r*.9),(c+r*.9,c+s*r*.9);d.line((a,b),fill=f,width=w)
                for x,y in(a,b):d.ellipse((x-w/2,y-w/2,x+w/2,y+w/2),fill=f)
        elif kind=='circle':d.ellipse((c-r-w/2,c-r-w/2,c+r+w/2,c+r+w/2),outline=f,width=w)
        else:d.rounded_rectangle((c-r*.88-w/2,c-r*.88-w/2,c+r*.88+w/2,c+r*.88+w/2),radius=w*.6,outline=f,width=w)
    return i
SETS={'xbox':(letter((67,160,55),'A'),letter((44,110,214),'X'),letter((214,54,44),'B')),
 'playstation':(shape('cross',(140,184,255)),shape('square',(255,150,205)),shape('circle',(255,104,96))),
 'nintendo':(letter((72,74,92),'B',34),letter((72,74,92),'Y',34),letter((72,74,92),'A',34))}      # same places, Nintendo's own letters
for k,v in SETS.items():
    for n,i in zip(('south','west','east'),v):i.resize((96,96),Image.LANCZOS).save(OUT+k+'_'+n+'.png')
