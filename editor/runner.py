"""Data-only editor jobs. Run from repository root."""
import shutil, sys, re, json, hashlib, subprocess as sp, os, zipfile, math
from pathlib import Path
from urllib.parse import urljoin
home=Path('.claude/skills/youtube-duo-edit')
work=Path('.editor-work')
out=Path('editor-output')
def load(path):
    return json.loads(path.read_text(encoding='utf8'))
def save(path,obj):
    path.write_text(json.dumps(obj,ensure_ascii=False,indent=2),encoding='utf8')
def sha(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def run(*args):
    sp.run(args,check=True)
def download(url,p,page):
    if not url.startswith(('https://www.aomoya.com/','https://miirriin.com/','https://soundeffect-lab.info/','https://amachamusic.chagasi.com/')):
        raise ValueError('unapproved source')
    run('curl','-fsSL','--proto','=https','--max-filesize','50000000','--retry','3','--max-time','90','-e',page,url,'-o',p)
def fetch(job):
    assets={}
    pictures=load(home/'references/BaconFX-sources.json')['assets']
    for key,x in zip(('timer','blue','white','shake','black','retort'),pictures,strict=True):
        if key in ('blue','white','black','shake'):
            assets[key]=dict(x,track='picture')
    for path in (home/'references').glob('SoundStock*.json'):
        bank=load(path)
        for x in bank['assets']:
            key=x['id'] if path.stem=='SoundStock' else path.stem+'.'+x['id']
            assets[key]=dict(name=x['name'],source=x['page'],terms=bank['terms'],sha256=x['sha256'],track='sound')
    report={}
    for c in job['cues']:
        key=c['id']
        if not re.fullmatch(r'[\w.-]+',key) or key not in assets:raise ValueError('unknown asset '+key)
        if key in report:continue
        x=assets[key].copy()
        page=x['source']
        print('Fetch',key,x['name'])
        dest=work/('asset-'+key)
        if x['track']=='sound':
            listing=work/('list-'+hashlib.sha256(page.encode()).hexdigest())
            if not listing.exists():download(page,listing,page)
            links=re.findall(r'href="([^"]+\.mp3)"\s+download="([^"]+)\.mp3"',listing.read_text())
            rel=next((u for u,n in links if n==x['name']),None)
            if not rel:raise ValueError('sound not found: '+x['name'])
            download(urljoin(page,rel),dest,page)
        else:
            download(x.pop('download'),dest,page)
            if key in ('white','black'):
                with zipfile.ZipFile(dest) as z:
                    if z.getinfo(x['name']).file_size>30000000:raise ValueError('unexpected size')
                    data=z.read(x['name'])
                dest.write_bytes(data)
        if sha(dest)!=x['sha256']:raise ValueError('source changed: '+key)
        report[key]=x
        save(out/'sources.json',report)
    # Licensed music is fetched from its official download page, not streamed or redistributed.
    music_catalog={x['id']:x for x in load(home/'references/HumanBGM.json')['tracks']}
    external={}
    for m in job.get('music',[]):
        key=m['id']
        if key not in music_catalog or key in external:continue
        x=music_catalog[key].copy()
        if not job.get('cast'):raise ValueError('external music requires cast mix')
        if not re.fullmatch(r'[\w-]+',key):raise ValueError('invalid music ID')
        page=x['source']
        listing=work/('music-page-'+key)
        download(page,listing,page)
        html=listing.read_text(encoding='utf8',errors='replace')
        hrefs=re.findall(r'href\s*=\s*["\']([^"\']+)["\']',html,re.I)
        url=x.pop('download')
        if url not in [urljoin(page,h) for h in hrefs]:raise ValueError('music download link no longer on official page: '+key)
        dest=work/('music-'+key)
        download(url,dest,page)
        meta=json.loads(sp.check_output(['ffprobe','-v','error','-show_format','-show_streams','-of','json',dest]))
        if not any(a['codec_type']=='audio' and a['codec_name']=='mp3' for a in meta['streams']):raise ValueError('not official MP3')
        seconds=float(meta['format']['duration'])
        if abs(seconds-x['expectedSeconds'])>3:raise ValueError('unexpected BGM length')
        actual=sha(dest)
        if x.get('sha256') and actual!=x['sha256']:raise ValueError('music changed')
        x.update(sha256=actual,track='sound',downloaded_seconds=seconds,license='Amacha terms',path=dest.name)
        external[key]=x
    save(work/'external-music.json',external)
    if not report:raise ValueError('no real assets')
    with open(os.environ['GITHUB_ENV'],'a') as f:
        print('NARRATE='+('no' if 'video' in job else 'yes'),file=f)
        print('FIXED_CAST='+('yes' if job.get('cast') else 'no'),file=f)
        print('ENGLISH_READOUT='+('yes' if job.get('englishReadout') else 'no'),file=f)
        if job.get('cast'):
            bank=job['voice']['bankId']
            print('BANK_ARCHIVED='+('yes' if (Path('editor/voice-banks')/bank/'bank.json').is_file() else 'no'),file=f)
def check_audio_understanding(job):
    contract=job.get('audioUnderstanding')
    if not contract or not contract.get('required'):return
    rows=job['dialogue']
    last=-1
    for q in contract['questions']:
        indices=[q['setupLine'],*q['exampleLines'],q['wrongLine'],q['answerLine']]
        if indices!=sorted(set(indices)) or indices[0]<=last or indices[-1]>=len(rows):raise ValueError('audio comprehension sequence')
        if not all(rows[i].get('readout') for i in q['exampleLines']):raise ValueError('missing spoken English example')
        if any(rows[i].get('readout') for i in (q['setupLine'],q['wrongLine'],q['answerLine'])):raise ValueError('missing Japanese context/answer')
        if not all(rows[i]['text'].strip() for i in indices):raise ValueError('empty spoken beat')
        last=indices[-1]
    save(out/'audio-understanding.json',dict(contract=contract,spoken_lines=[r['text'] for r in rows],note='Structural check only; not ASR or human listening comprehension.'))

def render(job):
    check_audio_understanding(job)
    sources=load(out/'sources.json')
    if 'video' in job:
        src=Path(job['video']).resolve()
        if not src.is_relative_to(Path.cwd()) or src.suffix!='.mp4':raise ValueError('repository MP4 required')
        times=dur=[]
    else:
        save(work/'dialogue.json',job['dialogue'])
        extra=[]
        if job.get('cast'):
            if job.get('vertical') and not job.get('shortLayout'):raise ValueError('vertical custom cast requires shortLayout')
            save(work/'cast-job.json',job)
            extra=['--cast-job',str((work/'cast-job.json').resolve())]
        run(sys.executable,home/'scripts/duo.py',work/'dialogue.json',work/'base',*(['--vertical'] if job.get('vertical') else []),*extra)
        src=work/'base/duo.mp4'
        for filename in ('dialogue.srt','YMM4.csv'):
            shutil.copyfile(work/'base'/filename,out/filename)
        if job.get('cast'):
            manifest=load(work/'base/voices.json')
            if manifest.get('engine')!='Irodori-TTS':raise ValueError('unexpected TTS engine')
            bank=manifest['bank']
            if bank['config']['bank_id']!=job['voice']['bankId']:raise ValueError('wrong bank')
            if len(manifest['utterances'])!=len(job['dialogue']):raise ValueError('missing voice manifest rows')
            for i,(u,row) in enumerate(zip(manifest['utterances'],job['dialogue'],strict=True)):
                role=row['role']
                if row.get('readout'):
                    e=load(work/'english/manifest.json')['utterances'][str(i)]
                    if u!=e or e['text']!=row['text'] or e['engine']!='Kokoro-82M':raise ValueError('English take mismatch')
                elif (u['line'],u['role'],u['voice'],u['reference_sha256'])!=(i,role,role,bank['roles'][role]['sha256']):raise ValueError('speaker drift at '+str(i))
                if sha(work/'base'/f'{i}.wav')!=u['sha256']:raise ValueError('voice take mismatch')
            shutil.copytree(Path('editor-voice-bank')/job['voice']['bankId'],out/'voice-bank')
            save(out/'voices.json',manifest)
            if job.get('englishReadout'):shutil.copyfile(work/'english/manifest.json',out/'english-voices.json')
            if job.get('voiceProbe'):
                shutil.copyfile(work/'base/dialogue.wav',out/'voice-probe.wav')
        lines,times,dur=load(work/'base/timeline.json')
        save(out/'timeline.json',dict(lines=lines,start=times,duration=dur))
    meta=json.loads(sp.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',src]))
    video=next(x for x in meta['streams'] if x['codec_type']=='video')
    width,height=video['width'],video['height']
    length=float(video.get('duration',meta['format']['duration']))
    audio=next(x for x in meta['streams'] if x['codec_type']=='audio')
    if abs(float(audio.get('duration',length))-length)>.15:
        raise ValueError('input A/V length mismatch')
    beats=job.get('beats',[])
    if not beats and times:
        for j,row in enumerate(job['dialogue']):
            beats.append(dict(start=times[j] if j else 0,end=times[j+1] if j+1<len(times) else length,
                              question=job.get('promise','構成要確認'),change=lines[j],picture=row.get('headline') or row.get('caption') or lines[j],
                              sound=row['role'],payoff=row.get('purpose','要試写')))
    if not beats:raise ValueError('provide beats for existing video')
    if job.get('cast'):
        rendered=load(work/'base/cast-cues.json')
        cues=[]
        if len(rendered['cues'])!=len(job['cues']):raise ValueError('missing applied cues')
        for record,c in zip(rendered['cues'],job['cues'],strict=True):
            k=c['id'];x=sources[k];p=work/('asset-'+k)
            if record['id']!=k or sha(p)!=x['sha256']:raise ValueError('cue identity')
            cues.append(dict(x,**record))
        for record in rendered['music']:
            cues.append(record)
            sources[record['id']]={k:v for k,v in record.items() if k not in ('start','end','method')}
        if not any(c['track']=='picture' for c in cues) or not any(c['track']=='sound' for c in cues):raise ValueError('missing media tracks')
        save(out/'sources.json',sources)
        final=out/'final.mp4'
        shutil.copyfile(src,final)
        sizes={k:float(next(x for x in meta['streams'] if x['codec_type']==k).get('duration',length)) for k in ('audio','video')}
        if abs(sizes['audio']-sizes['video'])>.09:raise ValueError('rendered A/V drift')
        save(out/'duration.json',dict(input_seconds=length,rendered_seconds=sizes))
        (out/'reviews').mkdir(exist_ok=True)
        save(out/'cut.json',dict(promise=job['promise'],beats=beats,cues=cues,expected_sha256=sha(final),cast=job['cast']['source']))
        run(sys.executable,home/'scripts/retention.py','review',out,final)
        report=load(next((out/'reviews').glob(sha(final)[:12]+'-*.json')))
        if report['unplanned']:raise ValueError('unplanned spans: '+str(report['unplanned']))
        run('ffmpeg','-loglevel','error','-i',final,'-vf',f'fps=9/{length},scale=320:-2,tile=3x3','-frames:v','1',out/'preview.jpg')
        return
    args=['ffmpeg','-y','-v','error','-filter_complex_threads','2','-i',src]
    filters=[]; picture='0:v'; sounds=['[0:a]']; cues=[];index=0
    for i,c in enumerate(job['cues']):
        k=c['id'];x=sources[k];file=work/('asset-'+k)
        if sha(file)!=x['sha256']:raise ValueError(k)
        if 'line' in c:
            j=c['line']
            if not 0<=j<len(times):raise ValueError('line index')
            t=times[j]+dur[j]*c.get('fraction',0)+c.get('offset',0)
        else:t=c['at']
        end=min(t+c['length'],length)
        if not 0<=t<end:raise ValueError(c)
        method='direct'
        if k=='shake':
            method='partial'
            with zipfile.ZipFile(file) as z:
                move,rotate=json.loads(z.read('catalog.json'))['ItemTemplates'][0]['Items'][0]['VideoEffects']
            dx,dy,angle=[float(obj[axis]['Values'][0]['Value']) for obj,axis in ((move,'X'),(move,'Y'),(rotate,'Z'))]
            filters.append(f"[{picture}]split[still{i}][j{i}];[j{i}]scale=trunc(iw*0.58)*2:trunc(ih*0.58)*2,rotate='{angle}*PI/180*sin(t*123)',crop={width}:{height}:'(iw-ow)/2+{dx}*sin(t*113)':'(ih-oh)/2+{dy}*cos(t*87)'[r{i}];[still{i}][r{i}]overlay=enable='between(t,{t},{end})'[p{i}]")
            picture=f'p{i}'
        else:
            args+=['-i',file];index+=1
            if x['track']=='sound':
                db=float(c.get('db',-12))
                if not -50<=db<=0:raise ValueError('gain')
                filters.append(f'[{index}:a]aresample=48000,atrim=duration={end-t},asetpts=PTS-STARTPTS,afade=t=out:st={max(0,end-t-.06)}:d=0.06,volume={db}dB,adelay={round(1000*t)}:all=1[a{i}]')
                sounds.append(f'[a{i}]')
            else:
                key={'blue':'colorchannelmixer=rr=0.08:gg=0.42:bb=1:aa=0.37','black':'colorkey=0x00ff00:0.4:0.15','white':'colorkey=black:0.14:0.24'}[k]
                filters.append(f"[{index}:v]scale={width}:{height},format=rgba,{key},setpts=PTS-STARTPTS+{t}/TB[o{i}];[{picture}][o{i}]overlay=enable='between(t,{t},{end})'[p{i}]")
                picture=f'p{i}'
        cues.append(dict(x,id=k,start=t,end=end,method=method))
    if len(sounds)<2 or picture=='0:v':raise ValueError('need picture and sound')
    filters.append(''.join(sounds)+f'amix=inputs={len(sounds)}:duration=first:normalize=0,loudnorm=I=-16:TP=-1.8:LRA=8[mix]')
    final=out/'final.mp4'
    run(*args,'-filter_complex',';'.join(filters),'-map','['+picture+']','-map','[mix]','-t',str(length),'-c:v','libx264','-crf','16','-preset','veryfast','-pix_fmt','yuv420p','-ar','48000','-c:a','aac','-b:a','192k','-movflags','+faststart',final)
    streams=json.loads(sp.check_output(['ffprobe','-v','error','-show_streams','-of','json',final]))['streams']
    sizes={x['codec_type']:float(x['duration']) for x in streams}
    if any(abs(sizes[k]-length)>.09 for k in ('audio','video')) or abs(sizes['audio']-sizes['video'])>.09:
        raise ValueError('rendered A/V drift')
    save(out/'duration.json',dict(input_seconds=length,rendered_seconds=sizes))
    (out/'reviews').mkdir(exist_ok=True)
    save(out/'cut.json',dict(promise=job.get('promise','Review actual edit'),beats=beats,cues=cues,expected_sha256=sha(final)))
    run(sys.executable,home/'scripts/retention.py','review',out,final)
    report=load(next((out/'reviews').glob(sha(final)[:12]+'-*.json')))
    if report['unplanned']:raise ValueError('unplanned spans: '+str(report['unplanned']))
    run('ffmpeg','-loglevel','error','-i',final,'-vf',f'fps=6/{length},scale=240:-2,tile=3x2','-frames:v','1',out/'preview.jpg')
if __name__=='__main__':
    action,name=sys.argv[1:]
    if not re.fullmatch(r'[\w-]+\.json',name):raise ValueError('job filename')
    work.mkdir(exist_ok=True);out.mkdir(exist_ok=True)
    job=load(Path('editor')/name)
    if job.get('cast'):
        voice=job.get('voice',{})
        if voice.get('engine')!='irodori' or not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_-]{0,100}',voice.get('bankId','')) or set(voice.get('roles',{}))!={'A','B'}:
            raise ValueError('cast requires explicit valid Irodori A/B voice bank')
    if job.get('prototype'):
        proto=job['prototype']
        if proto.get('mode')!='representative_scene' or not 0<proto.get('maxSeconds',0)<=60:
            raise ValueError('prototype must specify a representative scene and <=60 seconds')
        rows=job['dialogue']
        if not 0<len(rows)<=18 or sum(len(r['text']) for r in rows)>350:
            raise ValueError('prototype exceeds pre-synthesis text budget; select a smaller excerpt')
        if any(not 0<=c['line']<len(rows) for c in job['cues']+job.get('music',[])):
            raise ValueError('prototype cue outside selected excerpt')
        save(out/'prototype.json',dict(proto,utterances=len(rows),characters=sum(len(r['text']) for r in rows)))
    {'fetch':fetch,'render':render}[action](job)
