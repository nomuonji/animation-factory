"""Produce only the exact English lines with a separate, fixed English example voice."""
import json,sys,wave,hashlib
from pathlib import Path
import numpy as np
import torch
from huggingface_hub import hf_hub_download
from kokoro import KPipeline, KModel
job=json.loads(Path(sys.argv[1]).read_text())
spec=job['englishReadout']
repo='hexgrad/Kokoro-82M';rev=spec['modelRevision']
paths={name:hf_hub_download(repo,filename=name,revision=rev) for name in ('config.json','kokoro-v1_0.pth','voices/af_heart.pt')}
torch.set_num_threads(2)
model=KModel(repo_id=repo,config=paths['config.json'],model=paths['kokoro-v1_0.pth']).to('cpu').eval()
pipe=KPipeline(lang_code='a',repo_id=repo,model=model,device='cpu')
voice=torch.load(paths['voices/af_heart.pt'],map_location='cpu',weights_only=True)
out=Path('.editor-work/english');out.mkdir(parents=True,exist_ok=True)
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
records={}
for i,row in enumerate(job['dialogue']):
    if not row.get('readout'):continue
    pieces=[np.asarray(result.audio,dtype=np.float32) for result in pipe(row['text'],voice=voice,speed=1.0) if result.audio is not None]
    a=np.concatenate(pieces)
    if not np.isfinite(a).all() or np.max(np.abs(a))<.02 or not .3<len(a)/24000<12:raise ValueError('invalid English audio')
    dst=out/f'{i}.wav'
    with wave.open(str(dst),'wb') as w:
        w.setparams((1,2,24000,0,'NONE',''));w.writeframes((np.clip(a,-.99,.99)*32767).astype('<i2').tobytes())
    records[str(i)]={'line':i,'role':row['role'],'engine':'Kokoro-82M','voice':'af_heart','text':row['text'],'sha256':sha(dst),'duration':len(a)/24000}
(out/'manifest.json').write_text(json.dumps({'engine':spec,'weights':{n:sha(p) for n,p in paths.items()},'utterances':records},indent=2))
