"""Source-time editing primitives for footage with sound. All times in seconds."""
from pathlib import Path
import subprocess as sp, json, sys, tempfile, math
from PIL import Image,ImageDraw,ImageOps
from fx import font
import numpy as np

ff=['ffmpeg','-nostdin','-loglevel','error']
def decode(src,start,length,speed,w,h,rect=None):
    filters=[]
    if rect:
        x,y,r,b=rect
        filters.append(f'crop=iw*{r}:ih*{b}:iw*{x}:ih*{y}')
    filters += [f'setpts=(PTS-STARTPTS)/{speed}', 'fps=30',f'scale={w}:{h}:force_original_aspect_ratio=increase',f'crop={w}:{h}']
    return sp.Popen(ff+['-ss',str(start),'-i',str(src),'-an','-vf',','.join(filters),'-frames:v',str(length),'-pix_fmt','rgb24','-f','rawvideo','-'],stdout=sp.PIPE)

def frame(proc,w,h):
    buf=proc.stdout.read(w*h*3)
    if len(buf)!=w*h*3:raise ValueError('Source too short for edit')
    return Image.frombytes('RGB',(w,h),buf)

def audio(src,start,n):
    raw=sp.check_output(ff+['-ss',str(start),'-i',str(src),'-t',str(n/30),'-vn','-ac','2','-ar','48000','-f','f32le','-'])
    a=np.frombuffer(raw,np.float32).reshape(-1,2).copy()
    if len(a)<1600*n-1600:raise ValueError('audio underrun')
    fade=np.linspace(0,1,192)[:,None]
    a[:192]*=fade
    a[-192:]*=fade[::-1]
    return np.pad(a[:1600*n],((0,max(0,1600*n-len(a))),(0,0)))

def check(c):
    assert c['v']>=0 and c['dur']>=.1 and c.get('speed',1)>0
    if c.get('speed',1)!=1 and ('a' not in c or not c.get('label')):raise ValueError('label speed and explicitly set a (null = mute)')
    if 'box' in c:
        x,y,w,h=c['box']
        if min(x,y)<0 or min(w,h)<=0 or x+w>1 or y+h>1:raise ValueError('box outside frame')

def render(src,plan,out,w=1280,h=720):
    if Path(out).exists():raise FileExistsError(out)
    for c in plan:check(c)
    with tempfile.TemporaryDirectory() as td:
        raw=Path(td)/'audio.raw'
        vid=Path(td)/'v.mp4'
        enc=sp.Popen(ff+['-f','rawvideo','-s',f'{w}x{h}','-pix_fmt','rgb24','-r','30','-i','-','-c:v','libx264','-crf','16','-preset','veryfast','-pix_fmt','yuv420p',str(vid)],stdin=sp.PIPE)
        try:
            with raw.open('wb') as track:
                for c in plan:
                    n=round(c['dur']*30)
                    a=c.get('a',c['v'])
                    track.write(audio(src,a,n).tobytes() if a is not None else bytes(n*1600*8))
                    base=decode(src,c['v'],n,c.get('speed',1),w,h,c.get('crop'))
                    pip=c.get('pip')
                    if pip:
                        size=round(min(w,h)*pip.get('size',.28))//2*2
                        inset=decode(pip.get('src',src),pip['v'],n,1,size,size,pip.get('crop'))
                    for i in range(n):
                        im=frame(base,w,h)
                        d=ImageDraw.Draw(im)
                        p=i/max(n-1,1)
                        if pip:
                            face=frame(inset,size,size)
                            x=round((w-size)*pip.get('x',.95))
                            y=round((h-size)*pip.get('y',.1))
                            im.paste(ImageOps.expand(face,5,'#fff8de'),(x-5,y-5))
                        if 'box' in c:
                            x,y,b,r=c['box']
                            x,y,b,r=round(x*w),round(y*h),round(b*w),round(r*h)
                            q=min(1,p*2)
                            d.rounded_rectangle((x,y,x+b,y+r),12,outline='#ffce39',width=5)
                            d.line((x,y+r+7,x+b*q,y+r+7),'#ffce39',8)
                        if 'path' in c:
                            points=[(int(px*w),int(py*h)) for px,py in c['path']]
                            if len(points)<2:raise ValueError('path needs two points')
                            pos=min(p*1.35,1)*(len(points)-1)
                            j=min(int(pos),len(points)-2)
                            xx,yy=[points[j][k]+(points[j+1][k]-points[j][k])*(pos-j) for k in (0,1)]
                            d.line(points[:j+1]+[(xx,yy)],'#ffe15a',6,joint='curve')
                            d.ellipse((xx-9,yy-9,xx+9,yy+9),'#ffe15a','black',2)
                        if c.get('label'):
                            text=c['label']
                            f=font(round(min(w,h)*.04))
                            d.rounded_rectangle((0,0,max(328,54+f.getlength(text)),68),10,'#101623')
                            d.text((35,39),text,'#76ffcf',font=f,anchor='lm')
                        enc.stdin.write(im.tobytes())
                    if base.wait() or (pip and inset.wait()):raise RuntimeError('decode')
        finally:
            enc.stdin.close()
        if enc.wait():raise RuntimeError('encode')
        sp.run(ff+['-i',str(vid),'-f','f32le','-ar','48000','-ac','2','-i',str(raw),'-c:v','copy','-c:a','aac','-b:a','192k','-movflags','faststart',out],check=True)

if __name__=='__main__':
    if len(sys.argv)!=4:raise SystemExit('python edit.py source.mp4 plan.json output.mp4')
    src,plan,out=sys.argv[1:]
    info=json.loads(sp.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','stream=width,height','-of','json',src]))['streams'][0]
    render(src,json.loads(Path(plan).read_text(encoding='utf8')),out,info['width'],info['height'])
