from PIL import Image, ImageDraw, ImageFilter
import math, os
S=4; N=432*S
def P(v): return v*S

def background():
    im=Image.new('RGB',(N,N))
    px=im.load()
    c1=(255,255,255); c2=(205,222,250)
    for y in range(N):
        for x in range(N):
            t=(x+y)/(2*N)
            px[x,y]=tuple(int(c1[i]+(c2[i]-c1[i])*t) for i in range(3))
    return im

def foreground():
    im=Image.new('RGBA',(N,N),(0,0,0,0))
    d=ImageDraw.Draw(im)
    cx,cy=216,222
    # quả cầu web mờ phía sau
    R=128
    d.ellipse([P(cx-R),P(cy-R),P(cx+R),P(cy+R)],outline=(70,100,170,110),width=P(5))
    for k in (0.55,):
        d.ellipse([P(cx-R*k),P(cy-R),P(cx+R*k),P(cy+R)],outline=(70,100,170,80),width=P(4))
    d.line([P(cx),P(cy-R),P(cx),P(cy+R)],fill=(70,100,170,90),width=P(4))
    for dy in (-0.5,0,0.5):
        yy=cy+R*dy; w=R*math.sqrt(1-dy*dy)
        d.line([P(cx-w),P(yy),P(cx+w),P(yy)],fill=(70,100,170,90),width=P(4))
    # bóng đổ dưới mèo
    sh=Image.new('RGBA',(N,N),(0,0,0,0)); sd=ImageDraw.Draw(sh)
    sd.ellipse([P(cx-88),P(cy-60+10),P(cx+88),P(cy+80+10)],fill=(30,40,90,90))
    sh=sh.filter(ImageFilter.GaussianBlur(P(8)))
    im=Image.alpha_composite(im,sh); d=ImageDraw.Draw(im)
    orange=(24,24,30,255); dark=(60,60,70,255); cream=(40,40,48,255)
    # tai
    for sgn in (-1,1):
        pts=[(cx+sgn*84,cy-22),(cx+sgn*74,cy-96),(cx+sgn*26,cy-58)]
        d.polygon([(P(x),P(y)) for x,y in pts],fill=orange)
        pts2=[(cx+sgn*74,cy-38),(cx+sgn*68,cy-80),(cx+sgn*40,cy-56)]
        d.polygon([(P(x),P(y)) for x,y in pts2],fill=(70,70,82,255))
    # mặt
    d.ellipse([P(cx-96),P(cy-66),P(cx+96),P(cy+78)],fill=orange)
    # vằn trán
    for dx in (-18,0,18):
        d.line([P(cx+dx),P(cy-64),P(cx+dx),P(cy-40+(6 if dx==0 else 0))],fill=dark,width=P(7))
    # má kem + mõm
    d.ellipse([P(cx-62),P(cy+2),P(cx+2),P(cy+66)],fill=cream)
    d.ellipse([P(cx-2),P(cy+2),P(cx+62),P(cy+66)],fill=cream)
    # mắt
    for sgn in (-1,1):
        ex=cx+sgn*40; ey=cy-8
        d.ellipse([P(ex-17),P(ey-20),P(ex+17),P(ey+20)],fill=(190,235,70,255))
        d.ellipse([P(ex-5),P(ey-18),P(ex+5),P(ey+18)],fill=(15,15,20,255))
        d.ellipse([P(ex-12),P(ey-15),P(ex-5),P(ey-8)],fill=(255,255,255,255))
    # mũi + miệng
    d.polygon([(P(cx-11),P(cy+22)),(P(cx+11),P(cy+22)),(P(cx),P(cy+36))],fill=(235,130,150,255))
    d.line([P(cx),P(cy+36),P(cx),P(cy+46)],fill=(150,150,165,255),width=P(4))
    d.arc([P(cx-22),P(cy+34),P(cx),P(cy+56)],20,160,fill=(150,150,165,255),width=P(4))
    d.arc([P(cx),P(cy+34),P(cx+22),P(cy+56)],20,160,fill=(150,150,165,255),width=P(4))
    # ria
    for sgn in (-1,1):
        for k,dy in enumerate((-4,10)):
            d.line([P(cx+sgn*50),P(cy+30+dy),P(cx+sgn*104),P(cy+22+dy*2.2)],fill=(170,170,185,255),width=P(4))
    return im

bg=background().convert('RGBA'); fg=foreground()
out='/tmp/icon/res'
dens={'mdpi':1,'hdpi':1.5,'xhdpi':2,'xxhdpi':3,'xxxhdpi':4}
for name,m in dens.items():
    os.makedirs(f'{out}/drawable-{name}',exist_ok=True)
    os.makedirs(f'{out}/mipmap-{name}',exist_ok=True)
    s=int(108*m)
    bg.resize((s,s),Image.LANCZOS).convert('RGB').save(f'{out}/drawable-{name}/ic_launcher_background.png')
    fg.resize((s,s),Image.LANCZOS).save(f'{out}/drawable-{name}/ic_launcher_foreground.png')
    # biểu tượng cũ (hình vuông bo góc 48dp)
    L=int(48*m)
    comp=Image.alpha_composite(bg,fg)
    # cắt vùng 72/108 giữa rồi bo góc
    c=int(N*(72/108)); o=(N-c)//2
    comp=comp.crop((o,o,o+c,o+c)).resize((L*4,L*4),Image.LANCZOS)
    mask=Image.new('L',(L*4,L*4),0); ImageDraw.Draw(mask).rounded_rectangle([0,0,L*4-1,L*4-1],radius=int(L*4*0.22),fill=255)
    comp.putalpha(mask)
    comp.resize((L,L),Image.LANCZOS).save(f'{out}/mipmap-{name}/ic_launcher.png')
os.makedirs(f'{out}/mipmap-anydpi-v26',exist_ok=True)
open(f'{out}/mipmap-anydpi-v26/ic_launcher.xml','w').write('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background"/>
    <foreground android:drawable="@drawable/ic_launcher_foreground"/>
</adaptive-icon>
''')
# bản xem trước
prev=Image.alpha_composite(bg,fg).resize((512,512),Image.LANCZOS)
m=Image.new('L',(512,512),0); ImageDraw.Draw(m).ellipse([0,0,511,511],fill=255)
prev.putalpha(m); prev.save('/tmp/icon/preview.png')
