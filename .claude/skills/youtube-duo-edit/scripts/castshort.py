"""Shorts V3: centered compositions, auditory-led context, symmetric card placement."""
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
    # Symmetric card geometry; essential text stays inside x=80..640, y<=1080. The decorative layer can fill the entire frame.
    for k in range(-1280,720,85):
        d.line((k,0,k+1280,1280),fill='#eddae6' if role=='B' else '#d7eae3',width=3)
    d.rectangle((0,0,720,88),fill=navy)
    fit(54,44,'ドパ英語',29,200,'#fff4df','lm')
    n=1 if r['visual'].startswith('buy') else 2 if r['visual'].startswith('tell') else 3
    fit(666,44,'直訳トラップ  '+str(n)+'/3',26,355,'#fff4df','rm')
    for k in range(3):rect((48+k*212,99,248+k*212,108),color if k<n else '#cabed0',radius=4)
    # English is explicitly example audio, never attributed to the Japanese character.
    if english:
        rect((42,190,678,847),navy)
        fit(360,230,'英文を聞こう',32,530,'#fff4df')
        fit(360,294,v['title'],29,536,'#d8cce5')
        fit(360,394,'例文' if r['focusItem']==0 else '相手の返事',29,530,'#f8d78f')
        line=v['lines'][r['focusItem']]
        words=line.split();groups=['']
        for word in words:
            nxt=(groups[-1]+' '+word).strip()
            if c.font(54).getlength(nxt)>510 and groups[-1]:groups.append(word)
            else:groups[-1]=nxt
        for k,part in enumerate(groups):
            fit(360,491+(k-(len(groups)-1)/2)*69,part,54,515,'#fff9e9')
        if r['focusItem']==1:
            fit(360,671,'直訳じゃない。どういう意味？',31,530,'#f8d78f')
            # countdown is the actual remaining inter-line pause, not fabricated.
            if q>=1:
                rem=max(0,r['gap']-(u-u/max(q,.001)))
                rect((105,730,615,746),'#5a5169',radius=8)
                if rem>0:rect((105,730,105+round(510*min(1,rem/max(.01,r['gap']))),746),'#f8d78f',radius=8)
        else:fit(360,671,'次の返事に注目',32,520,'#f8d78f')
        fit(360,805,'英語例文音声（キャラとは別）',23,530,'#d8cce5')
        portrait('B',180,1130,246,False);portrait('A',540,1130,246,False)
        return im
    # Distinct hook / comic reaction / answer framing. A large active face and small listener.
    if phase in ('hook','setup'):
        rect((42,165,678,408),navy)
        fit(360,207,'この返事、どういう意味？',34,540,'#ffd983')
        fit(360,282,v['lines'][1],53,540,'#fff8eb')
        fit(360,365,v['title'],29,540,'#f5d5a3')
        portrait(role,360,863,438,True)
    elif phase=='recall':
        rect((42,170,678,562),paper,'#a68da9')
        fit(360,210,'３問の答え',36,530)
        for k,line in enumerate(v['lines']):
            fit(360,292+k*93,line,34,533,teal)
        portrait(role,220,873,300,True);portrait('A' if role=='B' else 'B',510,873,225,False)
    else:
        # Meaning and character occupy distinct planes; show only the focus phrase, no duplicate captions.
        rect((42,165,678,409),paper,'#a68da9')
        fit(360,205,v['title'],26,530,muted)
        fit(360,279,v['lines'][1],45,530)
        if phase=='answer':
            rect((65,330,655,391),'#d3eee3',radius=15)
            fit(360,361,v['translation'],34,520,teal)
        else:
            fit(360,361,'えっ…？',38,530,pink)
        # Fixed framing per cut; only smooth translation inside the shot, no mouth warping.
        # Switch sides with the actual speakers, rather than locking every active face to the left.
        if role=='A':
            portrait('B',145,879,195,False)
            portrait('A',435,879,447,True)
        else:
            portrait('B',283,879,447,True)
            portrait('A',574,879,195,False)
    # Foreground stock effect applied over portraits, with text protected.
    for start,end,key in c.events:
        if start<=t<end:
            frames=c.pictures[key];eff=frames[min(len(frames)-1,int((t-start)*15))].resize((720,460),Image.Resampling.BILINEAR)
            eff.putalpha(eff.getchannel('A').point(lambda a:round(a*.68)))
            im.paste(eff,(0,413),eff)
    d=ImageDraw.Draw(im)
    rect((42,891,678,1103),navy)
    rect((65,906,192,945),color,radius=12)
    fit(128,925,c.job['cast']['labels'][role],24,120,'#fff8eb')
    if phase=='wrong':fit(638,925,'モモの直訳',22,350,'#ffb3ca','rm')
    elif phase=='answer':fit(638,925,'リゼの答え',22,350,'#b6ead7','rm')
    for k,line in enumerate(r['caption'].splitlines()):
        fit(360,994+(k-(len(r['caption'].splitlines())-1)/2)*58,line,42,548,'#fff9eb')
    # No text below the UI-safe caption; bottom color block anchors the overall composition.
    d.rounded_rectangle((42,1150,678,1160),5,fill='#d7b4c8' if role=='B' else '#b1d4c9')
    return im
