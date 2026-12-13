"""Optional data-driven cast renderer for original long-form dialogue.
Uses the exact archived transparent character art, licensed music and editor source files.
"""
import base64, hashlib, io, math, subprocess as sp, json
from functools import lru_cache
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

class CastEdit:
    def __init__(self, job, root, work):
        self.job,self.root,self.work=job,root,work
        self.rows=job['dialogue']
        self.sprites={}
        for role in ('A','B'):
            path=(root/job['cast'][role]).resolve()
            if not path.is_relative_to(root):raise ValueError('cast path')
            data=base64.b64decode(path.read_text(),validate=True)
            expected=job['cast']['source'][role]
            if hashlib.sha1(('blob '+str(len(data))+'\0').encode()+data).hexdigest()!=expected:
                raise ValueError('cast source blob changed')
            im=Image.open(io.BytesIO(data)).convert('RGBA')
            # Remove only the isolated chroma artifact outside the male shoulder.
            ar=np.array(im); h,w=ar.shape[:2]
            if role=='B' and expected=='ddd332cd80cc2fb688771bcb86bfdedab4175eb6':
                yy,xx=np.indices((h,w))
                bad=(xx>w*.59)&(yy>h*.25)&(yy<h*.33)&(ar[:,:,0]>220)&(ar[:,:,1]<45)&(ar[:,:,2]<45)
                ar[bad,3]=0
            self.sprites[role]=Image.fromarray(ar)
        self.palette=[('#d3bd9c','#514535','#e5d1ac'),('#b9c7ba','#3e5751','#e5ddc2'),('#c6b6a4','#5a4b42','#f0d7a4'),('#b6b8ca','#3a4056','#eee0c4'),('#c7c9ae','#485b48','#eae5d1'),('#bdb1c5','#54425b','#ece0d4'),('#c8c4a8','#565b40','#f2e2ad')]
        self.pictures={}
        for k in {c['id'] for c in job['cues']} & {'white','black','blue'}:
            p=work/('asset-'+k)
            if k=='blue':
                a=Image.open(p).convert('RGBA').resize((1280,720),Image.Resampling.LANCZOS)
                a.putalpha(a.getchannel('A').point(lambda x: int(x*.40)))
                self.pictures[k]=[a]
            else:
                raw=sp.check_output(['ffmpeg','-v','error','-i',str(p),'-t','2','-vf','fps=15,scale=640:360','-f','rawvideo','-pix_fmt','rgb24','-'])
                frames=np.frombuffer(raw,np.uint8).reshape((-1,360,640,3))
                imgs=[]
                for f in frames:
                    x=f.astype(np.int16)
                    if k=='white':
                        alpha=np.clip((x.max(2)-38)*1.15,0,230).astype('uint8')
                        rgb=np.full_like(f,255)
                    else:
                        # Green-screen black lines: green area becomes transparent.
                        alpha=np.clip((145-(x[:,:,1]-np.maximum(x[:,:,0],x[:,:,2])))*2,0,210).astype('uint8')
                        rgb=np.zeros_like(f)
                    imgs.append(Image.fromarray(np.dstack([rgb,alpha]),'RGBA').resize((1280,720),Image.Resampling.BILINEAR))
                if not imgs: raise ValueError('empty visual '+k)
                self.pictures[k]=imgs
        self.essay_art={}
        self.events=[]; self.music_records=[]; self.cue_records=[]
        if job.get('essayNav'):
            from essay_svg import load_art
            self.essay_art=load_art(job,root)
            for i,row in enumerate(self.rows):
                for q in (0.0,0.8):
                    frame=self.draw(i,0,0,q,0.03)
                    if frame.size!=(1280,720):raise ValueError('essay frame size')
            print('Essay visual preflight passed:',len(self.rows),'rows,',len(self.essay_art),'SVG assets',flush=True)
    @staticmethod
    def audio(p,sr):
        return np.frombuffer(sp.check_output(['ffmpeg','-v','error','-i',str(p),'-ar',str(sr),'-ac','1','-f','f32le','-']),np.float32)
    def prepare(self,times,dur,n,sr):
        self.events=[]; self.music_records=[]; self.cue_records=[]
        audio=np.zeros(n+sr*2,dtype=np.float32)
        catalog={x['id']:x for x in json.loads((self.root/'catalog/asset-library.json').read_text())['music']}
        cache={}
        extfile=self.work/'external-music.json'
        external=json.loads(extfile.read_text()) if extfile.is_file() else {}
        for i,m in enumerate(self.job.get('music',[])):
            if m['id'] in external:
                x=external[m['id']];p=self.work/x['path']
                if x['license']!='Amacha terms' or not p.resolve().is_relative_to(self.work.resolve()):raise ValueError('unapproved external music')
            else:
                x=catalog[m['id']];p=self.root/x['path']
                if x['license']!='CC0-1.0':raise ValueError('unapproved library music')
            if hashlib.sha256(p.read_bytes()).hexdigest()!=x['sha256']:raise ValueError('music identity')
            a=self.audio(p,sr)
            if not len(a):raise ValueError('empty music')
            start=0 if i==0 else round(times[m['line']]*sr)
            end=round(times[self.job['music'][i+1]['line']]*sr) if i+1<len(self.job['music']) else n
            l=end-start; segment=np.tile(a,math.ceil(l/len(a)))[:l].copy()*10**(m.get('db',-24)/20)
            fade=min(round(.25*sr),l//2)
            if fade:segment[:fade]*=np.linspace(0,1,fade);segment[-fade:]*=np.linspace(1,0,fade)
            # Briefly lower the bed at punchlines and section cuts.
            for j,row in enumerate(self.rows):
                if row.get('close') and start<=times[j]*sr<end:
                    a0=max(0,round(times[j]*sr)-start);a1=min(l,a0+round(dur[j]*sr))
                    segment[a0:a1]*=.27
            # Keep the actual English examples intelligible; smoothly lower only the music.
            for j,row in enumerate(self.rows):
                if row.get('readout'):
                    lo=max(0,round(times[j]*sr)-start);hi=min(l,round((times[j]+dur[j])*sr)-start)
                    if hi<=lo:continue
                    ramp=min(round(.09*sr),(hi-lo)//2)
                    gain=np.full(hi-lo,.33,dtype=np.float32)
                    if ramp:gain[:ramp]=np.linspace(1,.33,ramp);gain[-ramp:]=np.linspace(.33,1,ramp)
                    segment[lo:hi]*=gain
            audio[start:end]+=segment
            self.music_records.append(dict(id=x['id'],name=x.get('title',x['id']),source=x['source'],terms=x.get('terms','CC0-1.0'),sha256=x['sha256'],track='sound',method='direct',start=start/sr,end=end/sr,credit=x.get('credit',''),creator=x.get('creator',''),downloaded_seconds=x.get('downloaded_seconds'),gain_db=m.get('db',-24)))
        for c in self.job['cues']:
            j=c['line'];start=times[j]+dur[j]*c.get('fraction',0)+c.get('offset',0)
            end=min(start+c['length'],n/sr)
            if not 0<=start<end:raise ValueError('cue outside timeline')
            k=c['id'];self.cue_records.append(dict(id=k,start=start,end=end,method='direct'))
            if k in self.pictures:
                self.events.append((start,end,k))
            else:
                if k not in cache:cache[k]=self.audio(self.work/('asset-'+k),sr)
                a=cache[k][:max(1,round((end-start)*sr))].copy()
                if not len(a):raise ValueError('empty SFX '+k)
                fade=min(round(.04*sr),len(a))
                a[-fade:]*=np.linspace(1,0,fade)
                at=round(start*sr)
                audio[at:at+len(a)]+=a*10**(c.get('db',-13)/20)
        self.events.sort()
        return audio
    @staticmethod
    @lru_cache(maxsize=40)
    def font(s):
        return ImageFont.truetype('/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc',s)
    def text(self,d,xy,s,size,color,anchor='mm',stroke=0):
        d.text(xy,s,font=self.font(size),fill=color,anchor=anchor,stroke_width=stroke,stroke_fill='#251e20')
    @lru_cache(maxsize=48)
    def sprite(self,role,h,close=False,mouth=0):
        src=self.sprites[role].copy()
        # Use the existing mouth pixels, not a replacement character or generic mouth.
        w,sh=src.size
        x,y=self.job['cast'].get('mouthCenters',{}).get(role,(.40,.239) if role=='A' else (.50,.231))
        rx,ry=round(w*.044),round(sh*.014)
        cx,cy=round(w*x),round(sh*y)
        if mouth:
            box=(cx-rx,cy-ry,cx+rx,cy+ry)
            # Stretch only the existing lip/teeth pixels. Skin remains the original artwork.
            rx=max(rx,round(w*.075));ry=max(ry,round(sh*.022))
            box=(cx-rx,cy-ry,cx+rx,cy+ry)
            stretch=mouth*3
            patch=src.crop(box).resize((2*rx,2*ry+stretch*2),Image.Resampling.BILINEAR)
            src.paste(patch,(cx-rx,cy-ry-stretch),patch)
        if close:src=src.crop((0,0,w,round(sh*.44)))
        return src.resize((round(src.width*h/src.height),h),Image.Resampling.LANCZOS)
    @lru_cache(maxsize=7)
    def background(self,chapter):
        a,b,c=self.palette[(chapter-1)%len(self.palette)]
        im=Image.new('RGB',(1280,720),a);d=ImageDraw.Draw(im)
        d.rectangle((0,0,1280,62),fill=b);d.rectangle((0,477,1280,720),fill=b)
        for x in range(0,1280,42):
            d.line((x,63,x,477),fill=c,width=1)
        d.rectangle((0,477,1280,483),fill='#221d1c')
        return im
    def draw(self,j,t,u,q,voice_amp):
        if self.job.get('shortLayout'):
            from castshort import draw_short
            return draw_short(self,j,t,u,q)
        if self.job.get('cognitiveLayout'):
            return self.draw_cognitive(j,t,u,q,voice_amp)
        row=self.rows[j];role=row['role'];chapter=row.get('chapter',1)
        a,b,c=self.palette[(chapter-1)%len(self.palette)]
        im=self.background(chapter).copy();d=ImageDraw.Draw(im)
        self.text(d,(30,31),self.job.get('brandLabel','GANBARU')+'  /  '+str(chapter).zfill(2),24,'#fff4d9','lm')
        self.text(d,(1250,31),row['chapterTitle'],25,'#fff4d9','rm')
        close=row.get('close',False)
        for who,x in [('B',225),('A',1055)]:
            talking=who==role and q<1
            if close and who!=role:continue
            h=(420 if close else 390)+(8 if talking else 0)
            bob=round(5*math.sin(u*10)) if talking else round(2*math.sin(t*1.7))
            p=self.sprite(who,h,close, min(3,int(voice_amp*22)) if talking else 0)
            center=(335 if who=='B' else 945) if close else x
            y=473-p.height+bob
            im.paste(p,(center-p.width//2,y),p)
        d=ImageDraw.Draw(im)
        center=(920 if role=='B' else 360) if close else 640
        width=520 if close else 460
        left,right=center-width//2,center+width//2
        d.rounded_rectangle((left,108,right,446),18,fill='#27272b',outline='#151518',width=5)
        d.rounded_rectangle((left+11,119,right-11,435),10,fill='#fff2d4')
        visual=self.job.get('visuals',{}).get(row.get('visual'))
        if visual:
            # Data-backed research cards: figures are exact or explicitly marked illustrations.
            v=visual
            mode=v.get('kind','text')
            ink='#26232c';red='#ad382e';green='#186c68';muted='#655a51'
            self.text(d,(center,153),v['title'],min(33,int((width-30)/max(1,len(v['title'])))),ink)
            if mode=='bars':
                vals=v['values']; labels=v['labels']; displays=v.get('display',[str(x) for x in vals])
                scale=v.get('scale',max(vals)); span=width-55
                for i,(label,value,num) in enumerate(zip(labels,vals,displays,strict=True)):
                    yy=193+i*(60 if len(vals)>2 else 91)
                    self.text(d,(left+25,yy),label,23,ink,'lm')
                    self.text(d,(right-25,yy),num,25,ink,'rm')
                    d.rounded_rectangle((left+25,yy+18,right-25,yy+36),6,fill='#ddcbb0')
                    progress=min(1,max(.06,u/.38)) if j==0 or self.rows[j-1].get('visual')!=row.get('visual') else 1
                    ww=max(1,round(span*value/scale*progress))
                    d.rounded_rectangle((left+25,yy+18,left+25+ww,yy+36),6,fill=red if i%2==0 else green)
            elif mode=='compare':
                for i,item in enumerate(v['items']):
                    yy=225+i*91
                    d.rounded_rectangle((left+22,yy-40,right-22,yy+39),8,fill=red if i==0 else green)
                    self.text(d,(center,yy-16),item[0],24,'#fff4da')
                    self.text(d,(center,yy+12),item[1],min(34,int((width-60)/max(1,len(item[1])))),'#fff4da')
            elif mode=='number':
                val=v['number'];self.text(d,(center,250),val,min(100,int((width-30)/max(1,len(val))*.95)),red)
                for i,txt in enumerate(v.get('lines',[])):
                    self.text(d,(center,321+i*34),txt,min(27,int((width-30)/max(1,len(txt)))),ink)
            else:
                for i,txt in enumerate(v['lines']):
                    yy=211+i*56
                    if i==0:d.rounded_rectangle((left+22,yy-23,right-22,yy+23),8,fill='#e9d3b1')
                    self.text(d,(center,yy),txt,min(32,int((width-52)/max(1,len(txt)))),ink if i==0 else muted)
            note=v.get('note','')
            if note:self.text(d,(center,415),note,min(18,int((width-30)/max(1,len(note)))),muted)
        else:
            # Each chapter has a physical object, not an identical title card.
            cx=center; y=223
            if chapter in (1,6):
                d.rounded_rectangle((cx-89,y-55,cx+89,y+64),8,fill='#f4e4c4',outline=b,width=4)
                d.rectangle((cx-89,y-55,cx+89,y-22),fill='#a4423e')
                for k in range(4):
                    for l in range(2):
                        d.rectangle((cx-64+k*43,y-6+l*31,cx-43+k*43,y+14+l*31),fill=b if (k+l+j)%5==0 else '#c4b39b')
            elif chapter in (2,7):
                d.rounded_rectangle((cx-85,y-61,cx+85,y+61),6,fill='#e4c99a',outline=b,width=4)
                for k in range(4):
                    d.line((cx-63,y-34+k*24,cx+63,y-34+k*24),fill=b,width=3)
                d.line((cx-65,y+45,cx+35,y-48),fill='#a4423e',width=9)
            elif chapter==3:
                d.rectangle((cx-91,y-45,cx+91,y+53),fill='#dac7a4',outline=b,width=4)
                d.rectangle((cx-105,y-66,cx+105,y-37),fill='#a4423e')
                self.text(d,(cx,y+4),'準備中',30,b)
            elif chapter==4:
                d.rounded_rectangle((cx-47,y-72,cx+47,y+77),13,fill='#292731',outline=b,width=4)
                d.rectangle((cx-37,y-55,cx+37,y+55),fill='#8f9ca2')
                for k in range(4):
                    d.rectangle((cx-30,y-47+k*24,cx+30,y-29+k*24),fill=['#b76e4c','#ece5c7','#3f6268','#8c5263'][(k+j)%4])
            else:
                d.ellipse((cx-67,y-67,cx+67,y+67),fill='#e7d0a5',outline=b,width=6)
                for k in range(12):
                    ang=k*math.tau/12
                    d.line((cx+51*math.sin(ang),y-51*math.cos(ang),cx+60*math.sin(ang),y-60*math.cos(ang)),fill=b,width=4)
                ang=(j*.46+min(u,5)*.1)
                d.line((cx,y,cx+47*math.sin(ang),y-47*math.cos(ang)),fill='#a4423e',width=7)
            lines=row['card'].splitlines()
            for k,s in enumerate(lines):
                self.text(d,(cx,343+k*36),s,min(30,int((width-28)/max(1,len(s)))),b)

        if row.get('headline'):
            d.rounded_rectangle((left-10,79,right+10,134),9,fill='#a4423e')
            self.text(d,(center,106),row['headline'].replace('\n',' '),min(34,int((width-10)/max(1,len(row['headline'])))),'#fff4d9',stroke=1)
        # Progress within the current chapter advances with the real spoken lines.
        d.rectangle((30,67,1250,73),fill='#9e8976')
        d.rectangle((30,67,30+round(1220*(j+min(q,1))/len(self.rows)),73),fill='#a4423e')
        for start,end,k in self.events:
            if start<=t<end:
                frames=self.pictures[k]
                effect=frames[min(len(frames)-1,int((t-start)*15))] if len(frames)>1 else frames[0]
                im.paste(effect,(0,0),effect)
        return im

    @lru_cache(maxsize=96)
    def essay_picture(self,key,w,h):
        return self.essay_art[key].resize((w,h),Image.Resampling.LANCZOS)

    def draw_cognitive(self,j,t,u,q,voice_amp):
        """16:9 editorial composition with a single visual task per beat.
        The study source and caption bands are never covered by effects.
        Reveal state is specified by the actual spoken beat, not a timer.
        """
        row=self.rows[j];role=row['role'];chapter=row['chapter']
        v=self.job['visuals'][row['visual']]
        mode=v.get('kind','text');layout=row.get('layout','board')
        bg,_,_=self.palette[(chapter-1)%len(self.palette)]
        ink='#241d23';muted='#51453c';accent='#9b302b'
        red='#a43830';teal='#15635e';header='#352e2d';paper='#fff3d8'
        im=Image.new('RGB',(1280,720),bg);d=ImageDraw.Draw(im)
        def fit(x,y,txt,size,width,col=ink,anchor='mm',minimum=20):
            txt=str(txt)
            while size>minimum and self.font(size).getlength(txt)>width:size-=1
            if self.font(size).getlength(txt)>width:raise ValueError('text overflow '+txt)
            self.text(d,(x,y),txt,size,col,anchor)
        def panel(box,color=paper,edge='#5c4b3e'):
            d.rounded_rectangle(box,18,fill=color,outline=edge,width=2)
        def portrait(who,x,y,h,large=False):
            if self.job.get('motionMode')=='smooth-bob':
                from speaker_motion import speaker_offset
                dx,dy=speaker_offset(u,q,who==role)
                # Render a fixed, undeformed sprite. Fractional translation prevents pixel snapping.
                p=self.sprite(who,h,large,0)
                if dx or dy:
                    pad=8
                    layer=Image.new('RGBA',(p.width+2*pad,p.height+2*pad))
                    layer.paste(p,(pad,pad))
                    shifted=layer.transform(layer.size,Image.Transform.AFFINE,(1,0,-dx,0,1,-dy),resample=Image.Resampling.BICUBIC)
                    im.paste(shifted,(x-p.width//2-pad,y-p.height-pad),shifted)
                else:
                    im.paste(p,(x-p.width//2,y-p.height),p)
                return
            active=who==role and 0<q<1
            energy=min(1,max(0,(voice_amp-.015)*9)) if active else 0
            # Active speaker has a short anticipatory lift and phrase-level nod;
            # the listening character stays still instead of dancing with the speech.
            lift=round(energy*9+3*math.sin(u*9)) if active else 0
            scale=round(h*(1+.026*energy)) if active else h
            mouth=min(4,round(energy*4)) if active else 0
            p=self.sprite(who,scale,large,mouth)
            im.paste(p,(x-p.width//2,y-p.height-lift),p)
        # Constant orientation cue, not a second headline competing with the evidence.
        d.rectangle((0,0,1280,61),fill=header)
        if self.job.get('essayNav'):
            # Preserve the original brand/chapter header; add a compact chapter strip
            # inside its existing band, not a new full-width screen design.
            fit(27,17,self.job.get('brandLabel','GANBARU')+'  /  '+str(chapter).zfill(2),22,260,'#ffdc85','lm')
            fit(1250,17,row['chapterTitle'],23,920,'#fff4e4','rm')
            steps=self.job['essayNav']['steps']
            w=1226/len(steps)
            for k,step in enumerate(steps):
                x=27+round(k*w);right_edge=27+round((k+1)*w)
                active=k+1==chapter
                done=k+1<chapter
                d.rounded_rectangle((x+2,33,right_edge-2,57),5,fill='#ead19a' if active else '#53645d' if done else '#433c39')
                fit((x+right_edge)//2,45,str(k+1)+' '+step,16,w-12,'#302a26' if active else '#f6e7ca',minimum=14)
        else:
            fit(27,30,self.job.get('brandLabel','GANBARU')+'  /  '+str(chapter).zfill(2),23,260,'#ffdc85','lm')
            fit(1250,30,row['chapterTitle'],26,700,'#fff4e4','rm')
        d.rectangle((0,62,1280,68),fill='#b8a48b')
        d.rectangle((0,62,round(1280*(j+min(q,1))/len(self.rows)),68),fill=teal if role=='A' else red)
        # Change shot scale only on a meaningful shift: question, evidence, result, interpretation.
        if layout=='speaker':
            panel((26,83,420,492),'#e3d1b1')
            portrait(role,223,494,400,True)
            left,right=452,1250
            panel((left,83,right,492))
        elif layout=='duo':
            panel((20,85,248,493),'#e3d1b1');panel((1032,85,1260,493),'#e3d1b1')
            portrait('B',134,493,375)
            portrait('A',1146,493,375)
            left,right=269,1011;panel((left,83,right,492))
        else:
            # Keep both cast members visible on evidence shots, without reducing the chart to a tiny card.
            panel((16,85,202,492),'#e3d1b1');panel((1078,85,1264,492),'#e3d1b1')
            portrait('B',109,488,345);portrait('A',1171,488,345)
            left,right=220,1060
            panel((left,83,right,492))
        cx=(left+right)//2;width=right-left
        fit(cx,124,row.get('visualTitle',v['title']),40,width-45)
        # Reveal only the specific facts currently being narrated; previous facts remain stable.
        count=row.get('revealCount',99)
        if q<row.get('revealAt',0):
            count=row.get('priorCount',count)
        if row.get('illustration') and self.essay_art:
            from essay_svg import LABELS
            key=row['illustration']
            # A dedicated illustration shot rather than shrinking a diagram behind text.
            pic=self.essay_art[key]
            maxw=round(width*.65)-30
            maxh=276
            factor=min(maxw/pic.width,maxh/pic.height)
            pw,ph=round(pic.width*factor),round(pic.height*factor)
            art=self.essay_picture(key,pw,ph)
            x=left+18+(maxw-pw)//2
            y=151+(276-ph)//2
            im.paste(art,(x,y),art)
            text_left=left+maxw+37
            text_width=right-text_left-20
            tx=(text_left+right-20)//2
            labels=LABELS[key].split('｜')
            notes=row.get('illustrationText',[])
            d.line((text_left-12,174,text_left-12,421),fill='#cdbb99',width=2)
            def wrap(txt,size):
                lines=['']
                for c in txt:
                    if lines[-1] and self.font(size).getlength(lines[-1]+c)>text_width:
                        lines.append('')
                    lines[-1]+=c
                return lines
            yy=187
            for i,label in enumerate(labels):
                size=25 if i==0 else 20
                for line in wrap(label,size):
                    fit(tx,yy,line,size,text_width,accent if i==0 else muted,minimum=16)
                    yy+=size+7
                yy+=6
            yy=max(285,yy+12)
            for note in notes:
                for line in wrap(note,23):
                    fit(tx,yy,line,23,text_width,ink,minimum=16)
                    yy+=30
            if yy>438:raise ValueError('illustration labels exceed panel '+key)
            fit(cx,444,'自作SVG・模式イラスト',18,width-35,muted,minimum=16)
        elif mode=='quote':
            # Full original passage first, with later focus added only when narrated.
            lines=v['lines']
            for k,txt in enumerate(lines):
                yy=194+k*65
                if k==row.get('focusItem',-1):
                    d.rounded_rectangle((left+20,yy-27,right-20,yy+27),9,fill='#efcf90')
                fit(cx,yy,txt,37,width-48,ink)
            if count>=1 and v.get('translation'):
                fit(cx,423,v['translation'],29,width-45,accent)
        elif mode=='compare':
            items=row.get('itemsOverride',v['items'])
            side_by_side=layout!='speaker'
            for k,item in enumerate(items):
                if side_by_side:
                    l=left+25+k*((width-65)//2+15);r=l+(width-65)//2
                    top,bottom=173,436
                else:
                    l,r=left+22,right-22;top=166+k*134;bottom=top+117
                revealed=k<count
                chosen=row.get('focusItem')==k
                fill=('#a43830' if k==0 else '#15635e') if revealed else '#e6dac3'
                d.rounded_rectangle((l,top,r,bottom),16,fill=fill,outline='#c17c16' if chosen else '#846c52',width=4 if chosen else 2)
                fit((l+r)//2,top+36,item[0],31,r-l-25,'#fff8e6' if revealed else muted)
                value=item[1] if revealed else '？'
                parts=value.split('／') if side_by_side else [value]
                for ix,part in enumerate(parts):
                    yy=top+(111+ix*75 if side_by_side else 83)
                    fit((l+r)//2,yy,part,48 if side_by_side else 34,r-l-28,'#ffe082' if chosen and revealed else '#fff8e6' if revealed else ink)
        elif mode=='number':
            # No numerical answer before it is spoken.
            val=v['number'] if count>=1 else '？'
            fit(cx,260,val,152 if layout=='hero' else 110,width-90,accent)
            for i,txt in enumerate(v.get('lines',[])):
                if count>=i+2:
                    fit(cx,370+i*47,txt,34,width-52,ink)
        elif mode=='bars':
            vals=v['values'];labels=v['labels'];displays=v.get('display',[str(x) for x in vals]);scale=v.get('scale',max(vals))
            for k,(label,value,num) in enumerate(zip(labels,vals,displays,strict=True)):
                yy=186+k*(100 if len(vals)<=2 else 70);l=left+46;r=right-46
                fit(l,yy,label,31,width*.62,ink,'lm')
                if k<count:
                    fit(r,yy,num,35,width*.25,accent,'rm')
                d.rounded_rectangle((l,yy+24,r,yy+50),9,fill='#dbc8a8')
                if k<count:
                    # Animate the actual bar once when a value is first introduced.
                    introduced=(j==0 or self.rows[j-1].get('visual')!=row['visual'] or self.rows[j-1].get('revealCount',99)<=k)
                    p=min(1,max(.04,(u-row.get('revealAt',0)*max(.001,u/max(q,.001)))/.38)) if introduced else 1
                    ww=max(1,round((r-l)*value/scale*p))
                    d.rounded_rectangle((l,yy+24,l+ww,yy+50),9,fill=red if k==0 else teal)
        else:
            lines=v['lines']
            for k,txt in enumerate(lines):
                yy=190+k*87
                if k>=count:
                    continue
                if k==row.get('focusItem',min(count-1,len(lines)-1)):
                    d.rounded_rectangle((left+26,yy-31,right-26,yy+31),12,fill='#ead3a8')
                fit(cx,yy,txt,40 if layout!='speaker' else 34,width-70,ink)
        note=v.get('note','')
        if note:fit(cx,467,note,22,width-45,muted)
        # Foreground effects must actually cross the scene, not just narrow hidden margins.
        # Composite after all hosts/cards; keep captions and citation band untouched.
        for start,end,k in self.events:
            if start<=t<end:
                frames=self.pictures[k]
                effect=frames[min(len(frames)-1,int((t-start)*15))] if len(frames)>1 else frames[0]
                field=effect.crop((0,69,1280,452))
                alpha=np.array(field.getchannel('A'),dtype=np.float32)
                # Attenuate only the data center, with soft shoulders, rather than masking it out.
                xx=np.arange(1280,dtype=np.float32)
                central=np.clip(np.minimum((xx-left+40)/85,(right+40-xx)/85),0,1)
                gain=(.82-.52*central)[None,:]
                alpha=np.clip(alpha*gain,0,255).astype(np.uint8)
                field.putalpha(Image.fromarray(alpha))
                im.paste(field,(0,69),field)
        d=ImageDraw.Draw(im)
        # Compact on-screen role cue for fullscreen evidence shots.
        d.rectangle((0,493,1280,535),fill=header)
        d.ellipse((24,507,38,521),fill=teal if role=='A' else red)
        fit(49,514,self.job['cast'].get('labels',{}).get(role,'女性ホスト' if role=='A' else '男性ホスト'),21,260,'#fff3da','lm')
        if self.job.get('essayNav'):
            takeaway=row.get('takeaway','')
            fit(240,514,'問い：'+row.get('questionShort',row['chapterTitle']),20,515,'#fff3da','lm',minimum=16)
            if takeaway:
                fit(1250,514,'ここまで：'+takeaway,20,470,'#ffdc85','rm',minimum=16)
        else:
            fit(1254,514,row.get('beatLabel',''),21,630,'#fff3da','rm')
        return im
