"""Portrait composition for Shorts: readable content in the left/central safe area."""
from PIL import Image, ImageDraw
import math
from speaker_motion import speaker_offset

def draw_short(c,j,t,u,q):
    r=c.rows[j];v=c.job['visuals'][r['visual']];role=r['role']
    english=r.get('readout',False)
    ink='#282334';muted='#686072';paper='#fff8ed';red='#a83862';teal='#176b70'
    color=teal if role=='A' else red
    im=Image.new('RGB',(720,1280),'#eee6f2')
    d=ImageDraw.Draw(im)
    def fit(x,y,txt,size,width,col=ink,anchor='mm'):
        while size>19 and c.font(size).getlength(txt)>width:size-=1
        if c.font(size).getlength(txt)>width:raise ValueError('short text overflow '+txt)
        c.text(d,(x,y),txt,size,col,anchor)
    def rounded(rect,fill,outline=None):
        d.rounded_rectangle(rect,20,fill=fill,outline=outline,width=3)
    # Reserve rightmost ~110px and lowest 225px for player UI.
    d.rectangle((0,0,720,105),fill='#2c263a')
    fit(35,48,'ドパ英語',29,220,'#fff4df','lm')
    fit(586,48,'直訳トラップ３選',28,345,'#fff4df','rm')
    d.rectangle((32,108,610,115),fill='#c9b9d1')
    d.rectangle((32,108,32+round(578*(j+min(q,1))/len(c.rows)),115),fill=color)
    # Shot scale is changed only at a speaker cut, not driven by audio amplitude.
    # During English example playback no character is falsely presented as its voice.
    for who,x in [('B',175),('A',455)]:
        active=who==role and not english
        h=287 if active else 235
        p=c.sprite(who,h,True,0)
        dx,dy=speaker_offset(u,q,active)
        if dx or dy:
            pad=8
            layer=Image.new('RGBA',(p.width+16,p.height+16))
            layer.paste(p,(pad,pad))
            p2=layer.transform(layer.size,Image.Transform.AFFINE,(1,0,-dx,0,1,-dy),resample=Image.Resampling.BICUBIC)
            im.paste(p2,(x-p.width//2-pad,420-p.height-pad),p2)
        else:im.paste(p,(x-p.width//2,420-p.height),p)
        d=ImageDraw.Draw(im)
        fit(x,439,c.job['cast']['labels'][who],23,245,color if active else muted)
        if active:d.rounded_rectangle((x-65,456,x+65,463),4,fill=color)
    rounded((30,479,610,817),paper,'#a68da9')
    fit(320,511,v['title'],32,542)
    if v['kind']=='quote':
        for k,line in enumerate(v['lines']):
            y=574+k*76
            if k==r.get('focusItem'):
                rounded((48,y-29,592,y+30),'#f3d69c')
            fit(320,y,line,36 if k==1 else 30,532)
        if v.get('translation'):
            rounded((48,692,592,760),'#dbeee8')
            fit(320,726,v['translation'],36,520,teal)
        else:
            fit(320,726,'どんな意味？',35,530,red)
        fit(320,789,v['note'],22,530,muted)
    else:
        for k,line in enumerate(v['lines']):fit(320,577+k*72,line,33,530,teal if k==r.get('focusItem') else ink)
        fit(320,789,v['note'],22,530,muted)
    # foreground effect in the portrait strip; never obscure the teaching card/captions.
    for start,end,key in c.events:
        if start<=t<end:
            frames=c.pictures[key];effect=frames[min(len(frames)-1,int((t-start)*15))]
            effect=effect.resize((720,340),Image.Resampling.BILINEAR)
            effect.putalpha(effect.getchannel('A').point(lambda a:round(a*.60)))
            im.paste(effect,(0,126),effect)
    d=ImageDraw.Draw(im)
    rounded((30,837,610,1045),'#30283f')
    fit(320,867,'英文読み上げ・米語音声' if english else c.job['cast']['labels'][role]+'  /  '+r['beatLabel'],21,540,'#e7d8eb')
    if q<1 or r.get('holdCaption'):
        for k,line in enumerate(r['caption'].splitlines()):
            fit(320,925+k*53,line,40,535,'#fff5db')
    # No essential information below y=1045.
    return im
