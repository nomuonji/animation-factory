"""Irodori synthetic reference voice bank and one persistent MF worker.
No human recording or third-party character voice is used. Identity is a named
reference file, not a random seed. Never silently switch engines or use none for dialogue.
"""
import base64, hashlib, json, os, subprocess, wave, re
from pathlib import Path

MODEL='irodori-tts-v5-mf'
DESIGN_MODEL='irodori-tts-v5'
VERSION='0.1.1'
def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def ensure_bank(bank,spec):
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_-]{0,100}',spec['bankId']):raise ValueError('invalid bank ID')
    bank.mkdir(parents=True,exist_ok=True)
    config=dict(runtime=VERSION,design_model=DESIGN_MODEL,model=MODEL,roles=spec['roles'],bank_id=spec['bankId'],design_steps=spec.get('designSteps',40))
    meta=bank/'bank.json'
    # An approved bank is immutable and portable across PRs, runners and cache expiry.
    archive=Path(__file__).resolve().parents[4]/'editor'/'voice-banks'/spec['bankId']
    if (archive/'bank.json').is_file():
        doc=json.loads((archive/'bank.json').read_text())
        if doc['config']!=config:raise ValueError('approved voice bank spec changed')
        for role,r in doc['roles'].items():
            source=archive/r['file']
            if sha(source)!=r['sha256']:raise ValueError('approved voice bank corrupted')
            target=bank/r['file']
            if target.exists() and sha(target)!=r['sha256']:raise ValueError('local approved voice bank differs')
            target.write_bytes(source.read_bytes())
        meta.write_text(json.dumps(doc,ensure_ascii=False,indent=2))
        return doc
    if meta.exists():
        doc=json.loads(meta.read_text())
        if doc['config']!=config:raise ValueError('voice bank spec changed')
        for role,r in doc['roles'].items():
            if sha(bank/r['file'])!=r['sha256'] or sha(bank/r['reference'])!=r['reference_sha256']:raise ValueError('voice bank corrupted')
        return doc
    if any(bank.iterdir()):raise ValueError('incomplete voice bank; do not silently regenerate')
    doc=dict(config=config,roles={})
    for role,r in spec['roles'].items():
        ref=bank/f'{role}.wav'
        voice=bank/f'{role}.voice.gguf'
        print(f'Creating synthetic reference {role}',flush=True)
        subprocess.run(['irodori-cpu','say',DESIGN_MODEL,'--steps',str(config['design_steps']),'--threads','2','--precision','f32','--voice','none','--voice-caption',r['caption'],'--instructions','自然に、明瞭に話す','--seed',str(r['seed']),'--text',r['referenceText'],'-o',str(ref)],check=True,timeout=300)
        print(f'Encoding reference {role}',flush=True)
        subprocess.run(['irodori-cpu','voice','--model',MODEL,str(ref),str(voice)],check=True,timeout=180)
        doc['roles'][role]=dict(file=voice.name,sha256=sha(voice),reference=ref.name,reference_sha256=sha(ref),origin='synthetic Irodori voice design; no person imitated')
    if len({x['sha256'] for x in doc['roles'].values()})!=2:raise ValueError('identical bank files')
    meta.write_text(json.dumps(doc,ensure_ascii=False,indent=2))
    return doc

class Worker:
    def __init__(self,bank,spec):
        self.bank=bank
        self.meta=ensure_bank(bank,spec)
        self.p=subprocess.Popen(['irodori-cpu','worker',MODEL,'--threads','2','--precision','f32',*sum((['--add-voice',f'{r}={bank/x["file"]}'] for r,x in self.meta['roles'].items()),[])],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,encoding='utf8',bufsize=1)
        self.ready=self.read()
        if self.ready.get('type')!='ready' or self.ready.get('protocol')!=4 or not {'A','B'}<=set(self.ready['model']['voices']):raise ValueError(f'irodori worker not ready: {self.ready}')
        self.sr=self.ready['model']['sample_rate']
    def read(self):
        line=self.p.stdout.readline()
        if not line:raise RuntimeError(f'irodori worker ended: {self.p.poll()}')
        return json.loads(line)
    def say(self,j,row,src):
        policy=row.get('voicePerformance')
        if not policy:
            return self._say(j,row,src,1000+j,row.get('delivery','自然な会話、明瞭に話す'))
        from voice_pitch import estimate,accept
        # First try exactly the approved audition seed and performance direction.
        # Only retry on a measured pitch outlier, at most two alternatives.
        attempts=[]
        for seed in (policy['seed'],policy['seed']+23,policy['seed']+47):
            record=self._say(j,row,src,seed,policy['instructions'])
            stat=estimate(src)
            attempts.append(dict(seed=seed,**stat))
            if accept(stat,policy):
                return dict(record,pitch=stat,attempts=attempts,pitchGate='pass')
        raise ValueError(f'voice pitch outside approved proxy envelope on line {j}: {attempts}')
    def _say(self,j,row,src,seed,instructions):
        role=row['role']
        req=dict(type='synthesize',id=str(j),text=row['text'],voice=role,seed=seed,speed=1.04,instructions=instructions)
        self.p.stdin.write(json.dumps(req,ensure_ascii=False)+'\n');self.p.stdin.flush()
        chunks=[];seq=0
        while True:
            x=self.read()
            if x.get('id')!=str(j):raise ValueError('worker response ID mismatch')
            if x['type']=='chunk':
                if x['seq']!=seq:raise ValueError('missing PCM chunk')
                chunks.append(base64.b64decode(x['pcm'],validate=True));seq+=1
            elif x['type']=='end':
                if x['stop']!='complete' or sum(map(len,chunks))!=2*x['samples']:raise ValueError('incomplete synthesis')
                break
            else:raise RuntimeError(str(x))
        with wave.open(str(src),'wb') as w:
            w.setparams((1,2,self.sr,0,'NONE',''));w.writeframes(b''.join(chunks))
        return dict(line=j,role=role,voice=role,reference_sha256=self.meta['roles'][role]['sha256'],sha256=sha(src),seed=x['seed'])
    def close(self):
        self.p.stdin.close()
        if self.p.wait(timeout=30)!=0:raise RuntimeError('worker failed on exit')
