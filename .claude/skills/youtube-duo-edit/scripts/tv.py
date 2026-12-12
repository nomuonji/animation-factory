"""Independent Japanese layouts. The third-party HTML is not executed."""
from PIL import Image,ImageDraw,ImageFont
import math
MODES=['aside','split-talk','corner','tate','rows','clock','speaker','pill','sweep-text','active-word']
def render(im,e,p):
    from fx import font
    w,h=im.size
    m=min(w,h)
    a=im.copy()
    d=ImageDraw.Draw(a)
    k=e['fx']
    parts=e['text'].split('|')
    col=e.get('color','#ffe34b')
    ink='#101426'
    white='#fffdf3'
    def rect(x,y,b,r,c,edge=None):
        d.rounded_rectangle((int(x),int(y),int(b),int(r)),max(1,int(.018*m)),c,edge,max(1,int(m*.006)))
    def text(x,y,s,sz,c=white,stroke=0,anchor='mm'):
        d.text((int(x),int(y)),s,fill=c,font=font(int(sz)),anchor=anchor,stroke_width=int(stroke),stroke_fill=ink)
    def fit(s,width,maximum):
        return min(maximum*m,width/max(len(s),1))
    t=1-(1-min(1,p*4))**3
    if k=='aside':
        y=h*(.72+.24*(1-t))
        s=parts[0]
        z=fit(s,w*.8,.119)
        rect(w*.06,y-z*.85,w*.94,y+z*.85,white,ink)
        text(w*.5,y,s,z,ink)
        text(w*.18,y-z*1.15,'編集部',m*.061,col,.009*m)
    elif k=='split-talk':
        for i,s in enumerate(parts[:2]):
            x=w*(.26+i*.48)
            y=h*.75
            if i and p<.25: continue
            rect(x-w*.23,y-.105*m,x+w*.23,y+.105*m,('#b11b42','#15558f')[i],white)
            text(x,y,s,fit(s,w*.41,.105))
    elif k=='corner':
        s=parts[0]
        z=fit(s,w*.42,.07)
        x=.97*w+(1-t)*w*.55
        rect(x-z*(len(s)+.85),.055*h,x,.055*h+1.69*z,ink)
        text(x-z*.41,.055*h+.78*z,s,z,col,0,'rm')
    elif k=='tate':
        s=parts[0]
        z=fit(s,h*.73,.126)
        x=w*e.get('x',.78)
        for i,ch in enumerate(s):
            if p>=i*.53/len(s):
                text(x,h*.48+(i-(len(s)-1)/2)*z,ch,z*.96,col if i>=len(s)-2 else white,z*.085)
    elif k=='rows':
        z=fit(max(parts,key=len),w*.81,.092)
        for i,s in enumerate(parts):
            if p>=.68*i/max(len(parts)-1,1):
                y=h*.51+(i-(len(parts)-1)/2)*z*1.48
                rect(w*.5-z*(len(s)/2+.48),y-z*.67,w*.5+z*(len(s)/2+.48),y+z*.67,ink)
                text(w*.5,y,s,z,col if i==len(parts)-1 else white)
    elif k=='clock':
        x=w*.06
        z=fit(parts[0],w*.48,.12)
        rect(x,.1*h,x+(len(parts[0])*.7+1)*z,.1*h+z*1.56,ink)
        text(x+.28*z,.1*h+z*.72,parts[0],z,white,0,'lm')
    elif k=='speaker':
        x=w*(.07-.93*(1-t))
        y=.73*h
        rect(x,y-.095*m,x+w*.86,y+.095*m,ink)
        rect(x,y-.20*m,x+.34*w,y-.073*m,col)
        text(x+.17*w,y-.142*m,parts[0],fit(parts[0],.3*w,.072),ink)
        text(x+.43*w,y,parts[1],fit(parts[1],.78*w,.104))
    elif k=='sweep-text':
        s=parts[0]
        z=fit(s,w*.84,.16)
        text(w*.5,h*.7,s,z,white,z*.07)
        b=a.copy()
        text(w*.5,h*.7,s,z,col,z*.07)
        xx=int(w*min(1,p*1.35))
        a.paste(b.crop((xx,0,w,h)),(xx,0))
    else:
        z=fit(''.join(parts),w*.78,.105)
        slots=[font(int(z)).getlength(s)+z*.45 for s in parts]
        x=(w-sum(slots))/2
        active=sum(p>=v for v in e.get('beats',[i/len(parts) for i in range(1,len(parts))]))
        for i,(s,width) in enumerate(zip(parts,slots)):
            y=h*.69
            if k=='pill' and i==active:
                rect(x,y-z*.77,x+width,y+z*.77,col)
                text(x+width/2,y,s,z,ink)
            else:
                text(x+width/2,y,s,z*(1.12 if k=='active-word' and i==active else .92),col if i==active else white,z*.06)
            x+=width
    return a
