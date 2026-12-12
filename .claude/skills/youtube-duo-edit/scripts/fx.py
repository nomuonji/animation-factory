"""Reusable RGB effects. Positions are fractions of the supplied image."""
from functools import lru_cache
from math import pi, sin, cos, exp, ceil
import random
from PIL import Image as I, ImageDraw as Draw, ImageFont, ImageOps, ImageChops, ImageFilter, ImageEnhance
import numpy as np

GROUPS = ['CAMERA','TYPE','FOCUS','LOOK','CUT']
NAMES = """punch 瞬間ズーム
drift 忍び寄り
pull 引きの間
quake 衝撃シェイク
tilt 傾きツッコミ
snap 二段寄り
bounce 弾む着地
dolly 横スライド
slam 叩きつけ文字
type 一文字ずつ
marker マーカー
stamp 判定ハンコ
bubble 吹き出し
tag 帯テロップ
jump 踊る文字
echo 文字残像
spot スポットライト
lens 拡大ルーペ
ring 手描き丸
arrow 追い矢印
target ピント枠
rays 集中線
spark 星のきらめき
confetti 紙吹雪
noir 白黒落ち
vhs アナログ再生
split 色ずれ
mosaic モザイク
ghost 多重残像
film 回想フィルム
cold 青ざめ
comic ポスター調
diagonal 斜めワイプ
iris 円形開き
blinds ブラインド
push 押し出し
tiles タイル反転
shutter シャッター
tear 破り紙
scan 走査線切替"""
LABELS=dict(line.split() for line in NAMES.splitlines())
KEYS=list(LABELS)
import tv
SOUNDS='pop ding click thud low sweep zip scratch bell fail success snap tick sparkle drum roll'.split()
K='#121321'
Y='#ffdb35'
R='#f63f52'
C='#5cf4dd'

@lru_cache(64)
def font(size):
    import os
    return ImageFont.truetype(os.getenv('FX_FONT','/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc'),max(1,int(size)))

def zoom(im,x,y,z):
    w,h=im.size
    a=x*(1-1/z)
    b=y*(1-1/z)
    return im.resize((w,h),I.Resampling.BILINEAR,box=(a,b,min(w,a+w/z),min(h,b+h/z)))

def fx(im,e,p,old=None):
    key=e['fx']
    if key in tv.MODES:return tv.render(im,e,p)
    idx=KEYS.index(key)
    w,h=im.size
    m=min(w,h)
    x,y=round(w*e.get('x',.5)),round(h*e.get('y',.5))
    u=1-(1-p)**3
    r=sin(pi*p)
    rng=random.Random(62)
    a=e.get('color',Y)
    if idx<8:
        if key=='punch':return zoom(im,x,y,1+.48*min(1,p*10)*min(1,(1-p)*5))
        if key=='drift':return zoom(im,x,y,1+.38*p**2)
        if key=='pull':return zoom(im,x,y,1+.85*(1-u))
        if key=='quake':return zoom(im,w*(.5+.47*sin(71*p)),h*(.5+.47*cos(89*p)),1+.16*(1-p)**2)
        if key=='tilt':
            b=sin(min(1,p*3)*pi/2)*(1-p)
            return zoom(im.rotate(10*b,I.Resampling.BILINEAR),w/2,h/2,1+.45*b*max(w/h,h/w)/1.8)
        if key=='snap':return zoom(im,x,y,1+.26*min(1,p*16)+.44*max(0,min(1,(p-.39)*16)))
        if key=='bounce':return zoom(im,w/2,h*(.5+.49*cos(20*p)),1+.39*(1-u))
        return zoom(im,w*(1-cos(pi*p))/2,y,1.45)
    out=im.copy()
    d=Draw.Draw(out)
    if idx<16:
        s=e['text']
        size=max(1,int(min(m*.16,w*.78/max(1,len(s)))))
        f=font(size)
        sw=max(1,size//16)
        tw=round(f.getlength(s))
        x=max(tw//2+size//2,min(w-tw//2-size//2,x))
        y=max(size,min(h-size,y))
        b=I.new('RGBA',(tw+size*2,size*3))
        j=Draw.Draw(b)
        bx,by=b.width//2,b.height//2
        def write(text,xx=bx,yy=by,fill=a,edge=K):
            j.text((xx,yy),text,font=f,fill=fill,anchor='mm',stroke_width=sw,stroke_fill=edge)
        if key=='type':
            write(s[:ceil(len(s)*min(1,p*1.8))],bx-tw//2+f.getlength(s[:ceil(len(s)*min(1,p*1.8))])/2)
        elif key=='jump':
            for k,ch in enumerate(s):
                t=max(0,p-.45*k/len(s))
                if t:write(ch,bx-tw/2+f.getlength(s[:k])+f.getlength(ch)/2,by-size*.72*sin(t*16)*exp(-5*t))
        elif key=='echo':
            for k,c in ((3,R),(2,C),(1,K),(0,'white')):
                write(s,bx-k*size*.25*(1-u),by+k*size*.21*(1-u),c)
        elif key=='marker':
            j.rectangle((size*.85,by-size*.13,size*.85+(tw+size*.3)*min(1,p*2.3),by+size*.6),a)
            write(s,fill='white')
        elif key=='stamp':
            j.rounded_rectangle((size*.65,size*.76,b.width-size*.65,size*2.24),sw*2,'#fff8e9',R,sw)
            write(s,fill=R,edge=R)
            b=b.rotate(-8,2,expand=True)
        elif key=='bubble':
            j.polygon([(size,by),(size*1.4,size*2.8),(size*2,by)],'white')
            j.rounded_rectangle((size*.55,size*.77,b.width-size*.55,size*2.2),size*.45,'white',K,sw)
            write(s,fill=K)
        elif key=='tag':
            j.rectangle((size*.62,size*.8,b.width-size*.62,size*2.19),K)
            j.rectangle((size*.62,size*.8,size*.78,size*2.19),a)
            write(s,fill='white')
            b=b.crop((0,0,max(1,int(b.width*min(1,p*3))),b.height))
            x-=int((tw+size*2-b.width)/2)
        else:write(s)
        if key in ('slam','stamp','bubble'):
            scale=1+(.65 if key!='bubble' else -.95)*exp(-10*p)*cos(18*p)
            b=b.resize(tuple(max(1,round(i*scale)) for i in b.size),2)
        out.paste(b,(round(x-b.width/2),round(y-b.height/2)),b)
    elif idx<24:
        rad=int(m*(.19+.08*(1-u)))
        lw=max(2,m//110)
        box=(x-rad,y-rad,x+rad,y+rad)
        if key in ('spot','lens'):
            mask=I.new('L',im.size)
            Draw.Draw(mask).ellipse(box,255)
            if key=='spot':
                out=I.composite(im,ImageEnhance.Brightness(im).enhance(.2),mask.filter(ImageFilter.GaussianBlur(lw*3)))
            else:
                out=I.composite(zoom(im,x,y,1+1.15*u),im,mask)
                Draw.Draw(out).ellipse(box,outline='white',width=lw)
        elif key=='ring':
            pts=[(x+rad*cos(i/60)*(1+.03*sin(i/17)),y+rad*.84*sin(i/60)+i*.00018*m) for i in range(int(450*min(1,p*3))+2)]
            d.line(pts,R,lw*2)
        elif key=='arrow':
            k=1 if x<w*.5 else -1
            xx=x+k*rad*(.38+.12*sin(p*15))
            d.line((xx+k*rad,y-rad,xx,y),a,lw*3)
            d.polygon([(xx-k*lw,y+lw),(xx+k*lw*8,y),(xx,y-lw*8)],a)
        elif key=='target':
            for k in (-1,1):
                for l in (-1,1):
                    xx=x+k*rad; yy=y+l*rad
                    d.line((xx-k*rad*.38,yy,xx,yy,xx,yy-l*rad*.38),C,lw)
            d.line((x-lw*2,y,x+lw*2,y),C,lw)
            d.line((x,y-lw*2,x,y+lw*2),C,lw)
        elif key=='rays':
            for i in range(70):
                t=i*pi/35+.04*p
                d.polygon([(x+rr*cos(t+b),y+rr*sin(t+b)) for rr,b in [(m*(.16+.32*rng.random()+.04*sin(i+24*p)),0),(w+h,.04),(w+h,-.04)]],'white')
        elif key=='spark':
            for i in range(14):
                xx=x+rng.uniform(-.44,.44)*m; yy=y+rng.uniform(-.33,.33)*m
                z=m*.065*max(0,sin(p*10+i))**2
                d.polygon([(xx+cos(t*pi/4)*z*(.28 if t%2 else 1),yy+sin(t*pi/4)*z*(.28 if t%2 else 1)) for t in range(8)],a if i%2 else 'white')
        else:
            for i in range(130):
                xx=x+rng.uniform(-1,1)*w*u
                yy=y+m*(1.7*p*p-rng.uniform(.7,2.1)*p)
                d.line((xx,yy,xx+lw*3*sin(21*p+i),yy+lw*2*cos(13*p+i)),[C,R,a,'white'][i%4],lw)
    elif idx<32:
        gray=ImageOps.grayscale(im)
        if key=='noir':out=ImageEnhance.Contrast(gray).enhance(1.65).convert('RGB')
        if key=='vhs':
            out=im.resize((w//3,h//3)).resize(im.size)
            for i in range(5):
                yy=int((p*h+i*h/5)%h)
                out.paste(ImageChops.offset(out.crop((0,yy,w,yy+7)),int(sin(i+12*p)*w*.06)),(0,yy))
            dd=Draw.Draw(out,'RGBA')
            for yy in range(0,h,4):dd.line((0,yy,w,yy),(10,16,27,70))
        if key=='split':
            rr,gg,bb=im.split()
            delta=round(m*.04*r)
            out=I.merge('RGB',(ImageChops.offset(rr,delta),gg,ImageChops.offset(bb,-delta)))
        if key=='mosaic':
            z=round(1+m*.056*r)
            out=im.resize((w//z,h//z)).resize(im.size,0)
        if key=='ghost':
            for i in range(1,5):out=I.blend(out,zoom(im,x,y,1+i*.21*r),.22)
        if key=='film':
            out=ImageOps.colorize(gray,'#291b16','#ffe5b2')
            dd=Draw.Draw(out,'RGBA')
            for i in range(3):
                xx=w*(rng.random()+.006*sin(33*p+i))
                dd.line((xx,0,xx,h),(255,255,215,75),1)
            for yy in range(-30,h,m//12):
                for xx in (m//40,w-m//22):dd.rectangle((xx,yy,xx+m//55,yy+m//24),'#18131a')
        if key=='cold':out=ImageOps.colorize(gray,'#0e1143','#b2f9ff')
        if key=='comic':
            out=ImageOps.posterize(ImageEnhance.Color(im).enhance(2),3)
            out=ImageChops.multiply(out,ImageOps.invert(gray.filter(ImageFilter.FIND_EDGES)).convert('RGB'))
    else:
        if old is None:raise ValueError('cut needs previous frame')
        v=p*p*(3-2*p)
        mask=I.new('L',im.size)
        j=Draw.Draw(mask)
        if key=='diagonal':
            xx=v*(w+h*.45)
            j.polygon([(0,0),(xx,0),(xx-h*.45,h),(0,h)],255)
        if key=='iris':
            rad=max((xx**2+yy**2)**.5 for xx in (x,w-x) for yy in (y,h-y))*v
            j.ellipse((x-rad,y-rad,x+rad,y+rad),255)
        if key=='blinds':
            for i in range(9):j.rectangle((0,h*i/9,w,h*(i+v)/9),255)
        if key=='push':
            xx=int(w*v)
            out.paste(old,(-xx,0));out.paste(im,(w-xx,0))
            return out
        if key=='tiles':
            for i in range(8):
                for k in range(6):
                    size=min(1,max(0,3*v-(i+k)/6))
                    j.rectangle((i*w/8,k*h/6,(i+size)*w/8,(k+size)*h/6),255)
        if key=='shutter':
            dark=I.new('RGB',im.size,K)
            height=int(h*abs(.5-v))
            j.rectangle((0,h/2-height,w,h/2+height),255)
            return I.composite(old if p<.5 else im,dark,mask)
        if key=='tear':
            points=[((w+90)*v-rng.randrange(90),yy) for yy in range(0,h+16,15)]
            j.polygon([(0,0)]+points+[(0,h)],255)
            d.line(points,'white',max(2,m//80))
        if key=='scan':
            j.rectangle((0,0,w,h*v),255)
            d.rectangle((0,h*v-8,w,h*v),C)
        out=I.composite(out,old,mask)
    return out

def sound(key,rate=48000):
    t=np.arange(rate)/rate
    noise=np.random.default_rng(58).normal(size=rate)
    def tone(hz,decay=8,glide=0,at=0):
        z=np.maximum(t-at,0)
        return np.sin(2*pi*(hz*z+.5*glide*z*z))*np.exp(-decay*z)*np.minimum(z*600,1)
    if key=='pop':s=tone(380,25,7500)
    elif key=='ding':s=tone(1340,5)+.32*tone(2680,7)
    elif key=='click':s=noise*np.exp(-120*t)+tone(1700,75)
    elif key=='thud':s=tone(152,14,-700)+.32*noise*np.exp(-50*t)
    elif key=='low':s=tone(85,5,-55)+.35*tone(170,6,-110)
    elif key=='sweep':s=np.convolve(noise,np.ones(16)/4,'same')*np.exp(-((t-.22)/.11)**2)
    elif key=='zip':s=tone(220,10,4600)
    elif key=='scratch':s=np.sin(2200*t+52*np.sin(34*t))*np.exp(-7*t)
    elif key=='bell':s=tone(660,5)+tone(990,5,0,.12)
    elif key=='fail':s=tone(349,7,-100)+tone(233,5,-105,.17)
    elif key=='success':s=sum(tone(h,7,0,i*.09) for i,h in enumerate([523,659,784,1046]))
    elif key=='snap':s=tone(830,42,-4500)+noise*np.exp(-59*t)
    elif key=='tick':s=tone(810,48)+tone(1120,50,0,.16)
    elif key=='sparkle':s=sum(tone(h,12,0,i*.045) for i,h in enumerate([1318,1975,2349,2637,3520]))
    elif key=='drum':s=tone(190,9,-220)+tone(130,7,-130,.155)
    elif key=='roll':s=sum(tone(210,33,0,i*.055) for i in range(12))+.09*noise*(t<.66)
    else:raise ValueError(key)
    s*=np.clip((1-t)*30,0,1)
    return s/max(abs(s))*.24

def expand(cues):
    from pathlib import Path
    import json
    recipes=json.loads((Path(__file__).resolve().parent.parent/'references/recipes.json').read_text(encoding='utf8'))
    result=[]
    for cue in cues:
        if 'recipe' not in cue:
            result.append(cue)
            continue
        for item in recipes[cue['recipe']]:
            e=dict(item)
            e['at']=cue['at']+item.get('at',0)
            for prop in ('x','y','color','text','gain'):
                if prop in cue and (prop not in ('x','y') or prop not in item):
                    e[prop]=cue[prop]
            result.append(e)
    validate(result)
    return result

def validate(events):
    for e in events:
        if not 0<=e['at'] or not 0<e.get('dur',.5):raise ValueError(e)
        if not all(0<=e.get(k,.5)<=1 for k in ['x','y']):raise ValueError(e)
        if 'sound' in e and e['sound'] not in SOUNDS:raise ValueError(e)
        if 'fx' in e:
            if e['fx'] in tv.MODES:
                chunks=e.get('text','').split('|')
                if not all(chunks) or (e['fx'] in ('speaker','split-talk') and len(chunks)!=2):
                    raise ValueError(e)
                if 'beats' in e and (len(e['beats'])!=len(chunks)-1 or any(not 0<b<1 for b in e['beats']) or sorted(set(e['beats']))!=e['beats']):
                    raise ValueError('bad word timing')
                continue
            if 8<=KEYS.index(e['fx'])<16 and not e.get('text'):raise ValueError(e)
        elif 'sound' not in e:raise ValueError(e)

def apply(im,events,t,previous,cache):
    for i,e in enumerate(events):
        p=(t-e['at'])/e.get('dur',.5)
        if p<0 or 'fx' not in e:continue
        if p>=1:
            cache.pop(i,None)
            continue
        if e['fx'] in KEYS[32:] and i not in cache:cache[i]=previous or I.new('RGB',im.size,K)
        im=fx(im,e,p,cache.get(i))
    return im

def process(source,events,destination):
    import subprocess as sp, json,tempfile
    from pathlib import Path
    events=expand(events)
    if Path(destination).exists():raise FileExistsError(destination)
    meta=json.loads(sp.check_output(['ffprobe','-v','error','-show_streams','-of','json',source]))
    v=next(s for s in meta['streams'] if s['codec_type']=='video')
    w,h=v['width'],v['height']
    if w%2 or h%2 or min(w,h)<120:raise ValueError('even frame dimensions >=120 required')
    cmd=['ffmpeg','-v','error','-nostdin']
    with tempfile.TemporaryDirectory() as temp:
        mp4=temp+'/video.mp4'
        read=sp.Popen(cmd+['-noautorotate','-i',source,'-vf','fps=30','-pix_fmt','rgb24','-f','rawvideo','-'],stdout=sp.PIPE)
        write=sp.Popen(cmd+['-f','rawvideo','-pix_fmt','rgb24','-s',f'{w}x{h}','-r','30','-i','-','-c:v','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p',mp4],stdin=sp.PIPE)
        previous=None
        cache={}
        n=0
        try:
            while True:
                buf=read.stdout.read(w*h*3)
                if not buf:break
                im=I.frombytes('RGB',(w,h),buf)
                write.stdin.write(apply(im,events,n/30,previous,cache).tobytes())
                previous=im
                n+=1
        finally:
            read.stdout.close()
            write.stdin.close()
        if read.wait() or write.wait() or n==0:raise RuntimeError('ffmpeg video')
        if any(e['at']>=n/30 for e in events):raise ValueError('cue outside video')
        args=cmd+['-i',mp4]
        inputs=[]
        if any(s['codec_type']=='audio' for s in meta['streams']):
            args+=['-i',source]
            inputs.append('[1:a:0]')
        if any('sound' in e for e in events):
            track=np.memmap(temp+'/fx.raw',mode='w+',dtype='<f4',shape=(n*1600,))
            for e in events:
                if 'sound' in e:
                    s=sound(e['sound'])*e.get('gain',.55)
                    pos=round(e['at']*48000)
                    track[pos:pos+len(s)]+=s[:len(track)-pos]
            track.flush()
            args+=['-ar','48000','-ac','1','-f','f32le','-i',temp+'/fx.raw']
            inputs.append(f'[{len(inputs)+1}:a:0]')
        if inputs:
            args+=['-filter_complex',''.join(inputs)+f'amix=inputs={len(inputs)}:normalize=0,alimiter=limit=0.89:level=0:latency=1,apad[a]','-map','0:v','-map','[a]','-c:a','aac','-b:a','192k']
        sp.run(args+['-t',str(n/30),'-c:v','copy','-movflags','faststart',destination],check=True)

if __name__=='__main__':
    import sys,json
    if len(sys.argv)!=4:raise SystemExit('python fx.py input.mp4 cues.json output.mp4')
    process(sys.argv[1],json.load(open(sys.argv[2],encoding='utf8')),sys.argv[3])
