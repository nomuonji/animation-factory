"""Check mux duration, caption intervals and actual caption pixels. Run on duo output."""
import json, subprocess, sys, re
from pathlib import Path
import numpy as np
from PIL import Image

out=Path(sys.argv[1])
movie=str(out/'duo.mp4')
lines,starts,lengths=json.loads((out/'timeline.json').read_text())
meta=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-of','json',movie]))
video,audio=[next(s for s in meta['streams'] if s['codec_type']==k) for k in ('video','audio')]
if abs(float(video['duration'])-float(audio['duration']))>.06 or float(audio['duration']) < starts[-1]+lengths[-1]-.01:
    raise ValueError('mux drift or truncated dialogue')
v=video['width']<video['height']
w,h=(216,384) if v else (384,216)
def seconds(value):
    a,b,c=map(float,value.replace(',','.').split(':'))
    return a*3600+b*60+c
cues=[(seconds(a),seconds(b)) for a,b in re.findall(r'([0-9:,]+) --> ([0-9:,]+)',(out/'dialogue.srt').read_text(encoding='utf-8-sig'))]
for start,length in zip(starts,lengths):
    group=[(a,b) for a,b in cues if start-.001<=a<start+length-.001]
    if not group or abs(group[0][0]-start)>.001 or abs(group[-1][1]-start-length)>.001 or any(x[1]!=y[0] for x,y in zip(group,group[1:])):
        raise ValueError(f'caption coverage at {start}')
shots={round(30*(a+(b-a)*.52)):i for i,(a,b) in enumerate(cues)}
sheet=Image.new('RGB',(w*4,h*((len(cues)+3)//4)))
proc=subprocess.Popen(['ffmpeg','-v','error','-i',movie,'-vf',f'scale={w}:{h}','-pix_fmt','rgb24','-f','rawvideo','-'],stdout=subprocess.PIPE)
i=0
errors=[]
while True:
    buf=proc.stdout.read(w*h*3)
    if not buf: break
    rgb=np.frombuffer(buf,np.uint8).reshape(h,w,3)
    if i in shots:
        k=shots[i]
        sheet.paste(Image.fromarray(rgb),((k%4)*w,(k//4)*h))
    t=i/30
    band=rgb[251:327] if v else rgb[165:212]
    lit=np.count_nonzero(band[:,:,1]>145)>10
    if any(a+.004<t<b-.004 for a,b in cues) and not lit: errors.append(('missing',i))
    if not any(a-.004<=t<=b+.004 for a,b in cues) and lit: errors.append(('stale',i))
    i+=1
sheet.save(out/'review.jpg',quality=92)
if proc.wait() or errors or i!=int(video['nb_frames']): raise ValueError((i,errors[:12]))
print(out, i, 'frames',len(cues),'cues',video['duration'],'seconds')
