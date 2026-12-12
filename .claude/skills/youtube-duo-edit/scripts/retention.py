"""Create a portable cut workspace and flag spans for editorial review."""
import argparse, hashlib, json, math, re, subprocess
from pathlib import Path
REF=Path(__file__).resolve().parents[1]/'references'
def read(p): return json.loads(p.read_text(encoding='utf8'))
def save(p,obj): p.write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
def digest(p):
    with p.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()
def init(root):
    root.mkdir(parents=True,exist_ok=False)
    for name in ['assets','stems','renders','reviews']:
        (root/name).mkdir()
    (root/'.gitignore').write_text('assets/\nstems/\nrenders/\n')
    save(root/'cut.json',dict(promise='',beats=[dict(start=0,end=None,question='',change='',picture='',sound='',payoff='')],cues=[]))
    save(root/'experiment.json',dict(previous_sha256=None,drop_second=None,evidence=None,hypothesis='',change='',owner_review=None,retention=None,comprehension=None,decision='pending'))
def example():
    return read(REF/'BaconSound.json')
def gaps(items,duration,threshold):
    last=0
    out=[]
    for a,b in sorted(items)+[(duration,duration)]:
        if a-last>=threshold: out.append([round(last,3),round(a,3)])
        last=max(last,b)
    return out
def review(cut,duration,threshold):
    if not math.isfinite(duration) or duration<=0 or not threshold>0: raise ValueError('duration / threshold')
    if not cut['promise'].strip() or not cut['beats']: raise ValueError('missing promise or beats')
    tracks={'picture':[],'sound':[]}
    spans=[]
    for kind in ['beats','cues']:
        for x in cut[kind]:
            a,b=x['start'],x['end']
            if not (0<=a<b<=duration+.05): raise ValueError(str(x))
            if kind=='beats':
                if not all(x[k].strip() for k in ['question','change','picture','sound','payoff']): raise ValueError('incomplete beat')
                spans.append((a,b))
            elif x['method']!='reference':
                if x['method'] not in ('direct','partial') or not re.fullmatch('[0-9a-f]{64}',x['sha256']) or not all(x[k].strip() for k in ['name','source','terms']): raise ValueError('missing provenance')
                tracks[x['track']].append((a,b))
    return dict(unplanned=gaps(spans,duration,.08),logged={k:len(v) for k,v in tracks.items()},review_windows={k:gaps(v,duration,threshold) for k,v in tracks.items()},note='素材記録の空白は要試写。自作カット、台詞、意図した間もある。実使用・視聴維持率を証明しない。')
def main():
    p=argparse.ArgumentParser()
    p.add_argument('action',choices=['init','example','review'])
    p.add_argument('dir',type=Path)
    p.add_argument('movie',nargs='?',type=Path)
    p.add_argument('--gap',type=float,default=3)
    a=p.parse_args()
    if a.action!='review':
        init(a.dir)
        if a.action=='example': save(a.dir/'cut.json',example())
        return
    cut=read(a.dir/'cut.json')
    data=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',str(a.movie)]))
    if not {'audio','video'}<={s['codec_type'] for s in data['streams']}:raise ValueError('missing A/V')
    sha=digest(a.movie)
    if cut.get('expected_sha256',sha)!=sha:raise ValueError('wrong reference media')
    res=review(cut,float(data['format']['duration']),a.gap)
    log=subprocess.run(['ffmpeg','-nostdin','-v','info','-xerror','-i',str(a.movie),'-vf','freezedetect=n=-50dB:d=2','-af','silencedetect=n=-48dB:d=0.6,ebur128=peak=true:framelog=verbose','-f','null','-'],check=True,stderr=subprocess.PIPE,text=True).stderr
    res['signals']=[s.split('] ')[-1].strip() for s in log.splitlines() if any(k in s for k in ['freeze_start','freeze_end','silence_start','silence_end',' LUFS','Peak:'])]
    res.update(movie_sha256=sha,cut_sha256=digest(a.dir/'cut.json'))
    target=a.dir/'reviews'/(sha[:12]+'-'+res['cut_sha256'][:10]+'.json')
    save(target,res)
    print(target,json.dumps(res,ensure_ascii=False))
if __name__=='__main__':main()
