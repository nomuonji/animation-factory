"""Audio-only cast audition. Same test utterances, two original banks; no MP4."""
import json,sys,shutil,wave
from pathlib import Path
sys.path.insert(0,str(Path('.claude/skills/youtube-duo-edit/scripts').resolve()))
from irodori_voice import Worker,sha
job=json.loads(Path(sys.argv[1]).read_text())
spec=job['voiceAudition'];out=Path('editor-output');out.mkdir(exist_ok=True)
if spec['mode']!='audio_only' or len(spec['cases'])!=2 or len(spec['lines'])!=2:raise ValueError('bounded audition required')
report=[]
for idx,bank in enumerate(spec['cases'],1):
    bankpath=Path('editor-voice-bank')/bank['bankId']
    worker=Worker(bankpath,bank)
    dest=out/f'pair-{idx}';dest.mkdir()
    try:
        frames=[]
        for k,row in enumerate(spec['lines']):
            src=dest/f'{row["role"]}.wav'
            record=worker.say(k,row,src)
            with wave.open(str(src),'rb') as audio:
                if audio.getnchannels()!=1 or audio.getsampwidth()!=2 or audio.getframerate()!=worker.sr:raise ValueError('unexpected PCM')
                if not 0<audio.getnframes()/worker.sr<=spec['maxSecondsPerTake']:raise ValueError('take duration')
                frames.append(audio.readframes(audio.getnframes()))
            report.append(dict(pair=idx,bank=bank['bankId'],**record))
        with wave.open(str(dest/'pair.wav'),'wb') as audio:
            audio.setparams((1,2,worker.sr,0,'NONE',''))
            audio.writeframes((b'\0'*(worker.sr*2//2)).join(frames))
        shutil.copytree(bankpath,dest/'voice-bank')
    finally:
        worker.close()
(out/'audition.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
