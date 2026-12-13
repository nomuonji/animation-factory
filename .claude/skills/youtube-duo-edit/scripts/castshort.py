"""Shorts V2: one visual task per shot, full-width punchy English cards, host closeups."""
from PIL import Image, ImageDraw
from speaker_motion import speaker_offset
import math

def draw_short(c,j,t,u,q):
    r=c.rows[j];v=c.job['visuals'][r['visual']];role=r['role'];phase=r.get('phase','answer')
    english=r.get('readout',False)
    ink='#252132';navy='#272136';muted='#61566c';paper='#fff8ed';pink='#a53365';teal='#116968'
    color=teal if role=='A' else pink
    im=Image.new('RGB',(720,1280), '#f8e9ef' if role=='B' else '#e8f3ee')
    d=ImageDraw.Draw(im)
    def fit(x,y,txt,size,width,col=ink,anchor='mm'):
        while size>19 and c.font(size).getlength(txt)>width:size-=1
        if c.font(size).getlength(txt)>width:raise ValueError('short text overflow '+txt)
        c.text(d,(x,y),txt,size,col,anchor)
    def rect(box,fill,outline=None,radius=20):
        d.rounded_rectangle(box,radius,fill=fill,outline=outline,width=3)
    def portrait(who,x,y,h,active):
        p=c.sprite(who,h,True,0)
        dx,dy=speaker_offset(u,q,active)
        if dx or dy:
            pad=8
            layer=Image.new('RGBA',(p.width+16,p.height+16))
            layer.paste(p,(pad,pad))
            p=layer.transform(layer.size,Image.Transform.AFFINE,(1,0,-dx,0,1,-dy),resample=Image.Resampling.BICUBIC)
            im.paste(p,(x-p.width//2,y-p.height+pad),p)
        else:im.paste(p,(x-p.width//2,y-p.height),p)
    # Background energy and strong identity bar. Rightmost 110px/lowest 225px reserved.
    for k in range(-1280,720,85):
        d.line((k,0,k+1280,1280),fill='#eddae6' if role=='B' else '#d7eae3',width=3)
    d.rectangle((0,0,720,88),fill=navy)
    fit(30,44,'ドパ英語',29,200,'#fff4df','lm')
    n=1 if r['visual'].startswith('buy') else 2 if r['visual'].startswith('tell') else 3
    fit(590,44,'直訳トラップ  '+str(n)+'/3',26,355,'#fff4df','rm')
    for k in range(3):rect((30+k*192,99,210+k*192,108),color if k<n else '#cabed0',radius=4)
    # English is explicitly example audio, never attributed to the Japanese character.
    if english:
        rect((25,151,610,807),navy)
        fit(320,190,'英文を聞こう',32,530,'#fff4df')
        fit(320,254,v['title'],29,536,'#d8cce5')
        fit(320,354,'例文' if r['focusItem']==0 else '相手の返事',29,530,'#f8d78f')
        line=v['lines'][r['focusItem']]
        words=line.split();groups=['']
        for word in words:
            nxt=(groups[-1]+' '+word).strip()
            if c.font(54).getlength(nxt)>510 and groups[-1]:groups.append(word)
            else:groups[-1]=nxt
        for k,part in enumerate(groups):
            fit(320,451+(k-(len(groups)-1)/2)*69,part,54,515,'#fff9e9')
        if r['focusItem']==1:
            fit(320,631,'直訳じゃない。どういう意味？',31,530,'#f8d78f')
            # countdown is the actual remaining inter-line pause, not fabricated.
            if q>=1:
                rem=max(0,r['gap']-(u-u/max(q,.001)))
                rect((65,690,575,706),'#5a5169',radius=8)
                if rem>0:rect((65,690,65+round(510*min(1,rem/max(.01,r['gap']))),706),'#f8d78f',radius=8)
        else:fit(320,631,'次の返事に注目',32,520,'#f8d78f')
        fit(320,765,'英語例文音声（キャラとは別）',23,530,'#d8cce5')
        portrait('B',143,1040,210,False);portrait('A',493,1040,210,False)
        return im
    # Distinct hook / comic reaction / answer framing. A large active face and small listener.
    if phase=='hook':
        rect((25,139,610,370),navy)
        fit(320,179,'これ、訳せる？',32,530,'#ffd983')
        fit(320,255,"I don't buy it.",53,530,'#fff8eb')
        fit(320,333,'買わない？ それとも…',30,530,'#f5d5a3')
        portrait(role,323,762,385,True)
    elif phase=='recall':
        rect((25,143,610,540),paper,'#a68da9')
        fit(320,183,'３問の答え',36,530)
        for k,line in enumerate(v['lines']):
            fit(320,268+k*93,line,34,533,teal)
        portrait(role,210,815,275,True);portrait('A' if role=='B' else 'B',490,815,205,False)
    else:
        # Meaning and character occupy distinct planes; show only the focus phrase, no duplicate captions.
        rect((25,139,610,375),paper,'#a68da9')
        fit(320,178,v['title'],26,530,muted)
        fit(320,250,v['lines'][1],45,530)
        if phase=='answer':
            rect((43,303,593,359),'#d3eee3',radius=15)
            fit(320,330,v['translation'],34,520,teal)
        else:
            fit(320,330,'えっ…？',38,530,pink)
        # Fixed framing per cut; only smooth translation inside the shot, no mouth warping.
        portrait(role,248,823,420,True)
        portrait('A' if role=='B' else 'B',530,823,192,False)
    # Foreground stock effect applied over portraits, with text protected.
    for start,end,key in c.events:
        if start<=t<end:
            frames=c.pictures[key];eff=frames[min(len(frames)-1,int((t-start)*15))].resize((720,430),Image.Resampling.BILINEAR)
            eff.putalpha(eff.getchannel('A').point(lambda a:round(a*.68)))
            im.paste(eff,(0,380),eff)
    d=ImageDraw.Draw(im)
    rect((25,835,610,1047),navy)
    rect((43,850,170,889),color,radius=12)
    fit(106,869,c.job['cast']['labels'][role],24,120,'#fff8eb')
    if phase=='wrong':fit(588,869,'モモの直訳',22,350,'#ffb3ca','rm')
    elif phase=='answer':fit(588,869,'リゼの答え',22,350,'#b6ead7','rm')
    for k,line in enumerate(r['caption'].splitlines()):
        fit(320,938+(k-(len(r['caption'].splitlines())-1)/2)*58,line,42,548,'#fff9eb')
    return im
