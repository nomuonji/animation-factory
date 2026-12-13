from PIL import Image, ImageDraw, ImageFont
from functools import lru_cache
import numpy as np, random, sys, wave, math
C = '#79e6db'
O = '#ffab65'
W = '#edf2ee'
G = '#a2b3bc'

@lru_cache(None)
def font(s):
    return ImageFont.truetype('/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc', s)
import argparse, os, json, csv, subprocess
from urllib.request import Request, urlopen
from urllib.parse import urlencode
import fx
from pathlib import Path
ap = argparse.ArgumentParser()
ap.add_argument('script', type=Path)
ap.add_argument('out', type=Path)
ap.add_argument('--takes', type=Path)
ap.add_argument('--vertical', action='store_true')
ap.add_argument('--cast-job',type=Path)
args = ap.parse_args()
rows = json.loads(args.script.read_text(encoding='utf-8'))
cast = None
if args.cast_job:
    from castedit import CastEdit
    cast=CastEdit(json.loads(args.cast_job.read_text()),Path.cwd().resolve(),args.script.resolve().parent)
if not rows:
    raise ValueError('empty dialogue')
for row in rows:
    if row.get('stage') not in (None,'desk','book','vacant','write','erase','invade','empty','weeks','invite','ping','message','credits'):
        raise ValueError('unknown stage')
    if 'take' in row and (type(row['take']) is not int or row['take'] < 0):
        raise ValueError('take must be a nonnegative integer')
    if row['role'] not in ('A', 'B') or not row['text'].strip():
        raise ValueError(row)
    if not 0 <= row.get('gap', 0.105) <= 5:
        raise ValueError('gap outside 0..5')
    for field in ['caption', 'before', 'headline']:
        words = row.get(field, row['text'] if field == 'caption' else '').splitlines()
        if len(words) > 2 or any((len(w) > (16 if field != 'headline' else 10) for w in words)):
            raise ValueError('split ' + field + ' ' + str(row))
    if ("before" in row or "reveal" in row) and (not row.get("before") or not 0 < row.get("reveal",0) < 1):
        raise ValueError('invalid reveal')
takes = args.takes.resolve() if args.takes else None
if takes:
    missing = [row.get('take', i) for i,row in enumerate(rows)
               if not (takes / f"{row.get('take', i)}.wav").is_file()]
    if missing:
        raise SystemExit(f'Missing take numbers: {missing}. Restore these files before rendering.')
args.out.mkdir(parents=True, exist_ok=False)
os.chdir(args.out)
lines = [r['text'] for r in rows]
girl = [j for j, r in enumerate(rows) if r['role'] == 'A']
sr = 24000
parts = []
times = []
dur = []
n = 7200
voice_manifest = None
voice_worker = None
if not takes and cast:
    from irodori_voice import Worker
    if cast.job.get('voice',{}).get('engine')!='irodori':
        raise ValueError('explicit Irodori bank required')
    bank=cast.root/'editor-voice-bank'/cast.job['voice']['bankId']
    voice_worker=Worker(bank,cast.job['voice'])
    voice_manifest=dict(engine='Irodori-TTS',version='0.1.1',model=voice_worker.meta['config']['model'],bank=voice_worker.meta,utterances=[])
for j, l in enumerate(lines):
    src = takes / f"{rows[j].get('take', j)}.wav" if takes else Path(f'{j}.wav')
    if voice_worker and rows[j].get('readout'):
        import shutil, hashlib
        eng=cast.work/'english'
        record=json.loads((eng/'manifest.json').read_text())['utterances'][str(j)]
        if record['text']!=l or record['role']!=rows[j]['role'] or record['engine']!='Kokoro-82M':raise ValueError('English readout identity')
        shutil.copyfile(eng/f'{j}.wav',src)
        if hashlib.sha256(src.read_bytes()).hexdigest()!=record['sha256']:raise ValueError('English audio integrity')
        voice_manifest['utterances'].append(record)
    elif voice_worker:
        voice_manifest['utterances'].append(voice_worker.say(j,rows[j],src))
    elif not takes:
        # Compatibility only for existing non-cast editor jobs. New named cast jobs must use fixed references.
        voice = ['42', '若い女性、明るくテンポよく話す'] if j in girl else ['17', '男性、淡々とした自然な会話']
        subprocess.run(['irodori-cpu', 'say', 'irodori-tts-v5-mf', '--threads', '2', '--precision', 'f32', '--voice', 'none', '--seed', voice[0], '--speed', '1.1', '--instructions', voice[1], '--text', l, '-o', str(src)], check=True, timeout=120)
    a = np.frombuffer(subprocess.check_output(['ffmpeg', '-loglevel', 'error', '-i', str(src), '-ar', str(sr), '-ac', '1', '-f', 'f32le', '-']), np.float32)
    if not np.isfinite(a).all() or np.count_nonzero(abs(a) > 0.014) < 100:
        raise ValueError(f'silent/corrupt take {j}')
    nz = np.where(abs(a) > 0.014)[0]
    a = a[max(0, nz[0] - 900):nz[-1] + 1700]
    a = a * 0.115 / np.sqrt(np.mean(a * a))
    times.append(n / sr)
    dur.append(len(a) / sr)
    parts.append(a)
    n += len(a) + int(sr * rows[j].get('gap', 0.105))
if voice_manifest:
    voice_worker.close()
    Path('voices.json').write_text(json.dumps(voice_manifest,ensure_ascii=False,indent=2))
if cast and cast.job.get('prototype') and n/sr>cast.job['prototype']['maxSeconds']:
    raise ValueError(f'prototype duration {n/sr:.2f}s exceeds cap; shorten the excerpt before encoding')
z = np.zeros(n + sr * 2)
for start, a in zip(times, parts):
    k = round(start * sr)
    z[k:k + len(a)] = a
dialogue = z.copy()
np.random.seed(6)

def note(at, h, vol=0.05, dec=8, sweep=0, noise=0):
    k = int(sr * at)
    u = np.arange(sr) / sr
    z[k:k + sr] += vol * (np.sin(6.283 * (h * u + sweep * u * u)) + noise * np.random.randn(sr)) * np.exp(-dec * u) * np.minimum(1, u * 300)
for k, t in enumerate([] if cast else np.arange(0, n / sr, 0.125)):
    if rows[max(0, np.searchsorted(times, t, side='right') - 1)].get('quiet'):
        continue
    root = [146.83, 196, 130.81, 164.81][k // 16 % 4]
    if k % 8 in (0, 3, 6):
        note(t, root / 2, 0.049, 8)
        note(t, root, 0.019, 10)
    if k % 4 == 2:
        note(t, 200, 0.019, 35, 0, 1)
    if k % 8 in (1, 4, 7):
        note(t, root * [2, 3, 2.5, 4][k // 3 % 4], 0.026, 13)
for j, row in enumerate([] if cast else rows):
    at = times[j] + row.get('reveal',0) * dur[j]
    if row.get('stage') == 'weeks':
        for beat, pitch in enumerate((440,554,659,830)):
            strike = times[j] + beat * dur[j]/4
            note(strike, pitch, .065, 3)
            note(strike, pitch/2, .04, 4)
    if row.get('hit'):
        down = row['hit'] == 'drop'
        note(at, 170 if down else 590, 0.13, 8, -260 if down else 620, 0.12)
        if not down:
            note(at + 0.1, 880, 0.09)
events = []
for j,row in enumerate(rows):
    for cue in row.get('effects', []):
        at = times[j] + cue.get('offset',0)
        if cue.get('onReveal'):
            at += dur[j] * row['reveal']
        events.extend(fx.expand([{**cue,'at':at}]))
for e in events:
    if e['at'] >= n / sr:
        raise ValueError('effect outside film')
    if 'sound' in e:
        pos=round(e['at']*sr)
        z[pos:pos+sr]+=fx.sound(e['sound'],sr)*e.get('gain',.55)
if cast:
    z+=cast.prepare(times,dur,n,sr)
    Path('cast-cues.json').write_text(json.dumps(dict(cues=cast.cue_records,music=cast.music_records),ensure_ascii=False))
for name, stem in [('dialogue', dialogue), ('music-fx', z - dialogue)]:
    with wave.open(name + '.wav', 'wb') as w:
        w.setparams((1, 2, sr, 0, 'NONE', ''))
        w.writeframes((np.clip(stem[:n], -0.99, 0.99) * 31000).astype('<i2').tobytes())
with wave.open('mix.wav', 'wb') as w:
    w.setparams((1, 2, sr, 0, 'NONE', ''))
    w.writeframes((np.tanh(z[:n] * 1.45) * 31000).astype('<i2').tobytes())
json.dump([lines, times, dur], open('timeline.json', 'w'), ensure_ascii=False)
K = '#12111c'
Y = '#ffde39'
R = '#ff5260'
B = '#4cf5ed'
F = '#fff6dc'

@lru_cache(None)
def typepic(s, size, col, b):
    f = font(size)
    a = Image.new('RGBA', (int(f.getlength(s)) + b * 4 + 12, size * 2))
    p = ImageDraw.Draw(a)
    for dy, c in [(b, K), (0, col)]:
        p.text((a.width // 2, size + dy), s, c, font=f, anchor='mm', stroke_width=b, stroke_fill=K)
    return a

def title(x, y, s, size, col=F, b=6, scale=1, rot=0):
    a = typepic(s, size, col, b)
    if abs(scale - 1) > 0.01:
        a = a.resize((int(a.width * scale), int(a.height * scale)), 2)
    if rot:
        a = a.rotate(rot, 2, expand=True)
    im.paste(a, (round(x - a.width / 2), round(y - a.height / 2)), a)

def host(x, y, g, s, talk, shock=False):
    c = R if g else B

    def rect(a, b, e, f, r, fill, edge=K, w=6):
        d.rounded_rectangle((x + a * s, y + b * s, x + e * s, y + f * s), r * s, fill, edge, max(1, int(w * s)))
    rect(-62, 28, 62, 130, 38, c)
    rect(-34, 70, 34, 108, 10, K)
    for k in [-1, 1]:
        rect(63 * k - 19, 59, 63 * k + 19, 93, 16, F)
        if g:
            rect(45 * k - 14, -110, 45 * k + 14, -27, 14, c)
    if not g:
        d.line((x, y - 35 * s, x + 31 * s, y - 83 * s), K, int(7 * s))
        rect(20, -96, 44, -72, 12, Y)
    rect(-90, -58, 90, 62, 34, c)
    rect(-77, -45, 77, 46, 26, K)
    for k in [-1, 1]:
        m = k * 32 + (6 if g else -6)
        if shock:
            rect(m - 16, -32, m + 16, 1, 16, F)
            rect(m - 5, -21, m + 5, -10, 5, K)
        else:
            rect(m - 7, -23, m + 7, -20 + (3 if (t + g * 0.32) % 2.6 < 0.1 else 24), 7, F, F, 1)
        rect(k * 51 - 8, 9, k * 51 + 8, 13, 2, c, c, 1)
    h = 5 + (26 * min(1, float(np.std(dialogue[frame * 800:frame * 800 + 800])) * 7) if talk else 0)
    rect(-14, 10, 14, 10 + h, 6, F, F, 1)
V = args.vertical
W, H = (720, 1280) if V else (1280, 720)
bg = Image.new('RGB', (W, H), '#202035')
for x in range(-H, W, 28):
    ImageDraw.Draw(bg).line((x, H, x + H, 0), '#282942', 9)

def words(text, x, y, width, size, color):
    ls = text.splitlines()
    for i, w in enumerate(ls):
        fs = min(size, int((width - 32) / max(1, len(w))))
        title(x, y + (i - (len(ls) - 1) / 2) * (size + 12), w, fs, color, 5)
encoder = subprocess.Popen(['ffmpeg', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}', '-r', '30', '-i', '-', '-i', 'mix.wav', '-af', 'loudnorm=I=-16:TP=-1.5:LRA=10', '-ar', '48000', '-c:a', 'aac', '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '17', '-pix_fmt', 'yuv420p', '-movflags', 'faststart', 'duo.mp4'], stdin=subprocess.PIPE)
with open('YMM4.csv', 'w', encoding='utf-8-sig', newline='') as f:
    writer = csv.writer(f)
    for j, l in enumerate(lines):
        writer.writerow(['ミミ' if j in girl else 'モニタ', l])

def tc(t):
    m = round(t * 1000)
    return f'{m // 3600000:02}:{m // 60000 % 60:02}:{m // 1000 % 60:02},{m % 1000:03}'
with open('dialogue.srt', 'w', encoding='utf-8-sig') as f:
    cue = 0
    for j, row in enumerate(rows):
        start = times[j]
        end = start + dur[j]
        if 'before' in row:
            middle = start + row['reveal'] * dur[j]
            cue += 1
            print(cue, tc(start) + ' --> ' + tc(middle), row['before'], '', sep='\n', file=f)
            start = middle
        cue += 1
        print(cue, tc(start) + ' --> ' + tc(end), row.get('caption', row['text']), '', sep='\n', file=f)
previous, cache = None, {}
for frame in range(math.ceil(n / sr * 30)):
    t = frame / 30
    j = max(0, np.searchsorted(times, t, side='right') - 1)
    u = max(0, t - times[j])
    q = u / dur[j]
    g = j in girl
    pop = 1 + 0.2 * math.sin(min(1, u / 0.23) * math.pi)
    im = bg.copy()
    d = ImageDraw.Draw(im)
    row = rows[j]
    focus = row.get('close', False)
    x = 330 if V else 640
    if cast:
        im=cast.draw(j,t,u,q,float(np.std(dialogue[frame*800:frame*800+800])))
        if im.size!=(W,H):raise ValueError('cast frame shape mismatch')
        d=ImageDraw.Draw(im)
    elif row.get('stage') and not focus:
        import office
        office.draw(im, row, u, q, t, font, host, g, V)
    elif focus:
        im.paste('#ed3952' if g else '#087e87', (0, 0, W, H))
        cx, cy = (330, 609) if V else (330, 319)
        for k in range(48):
            b = math.pi * k / 24 + t * 0.08
            d.polygon([(cx + r * math.cos(a), cy + r * math.sin(a)) for r, a in [(170 + 90 * (k % 3), b), (1600, b - 0.04), (1600, b + 0.04)]], F)
        host(cx, cy, g, 2.25 * pop, q < 1, True)
    else:
        for h in [True, False]:
            talk = g == h and q < 1
            host(x + (-1 if h else 1) * (153 if V else 305), (633 if V else 342) - (10 * math.sin(u * 14) if talk else 0), h, (1.33 if V else 1.85) * (1.07 if talk else 1), talk)
    early = q < row.get('reveal', 0)
    if not early and not cast:
        words(row.get('headline', ''), x if V or not focus else 895, 274 if V else 296 if focus else 87, 580 if V or focus else 1090, 76 if focus else 55, Y)
    if events:
        height = 820 if V else 535
        scene = im.crop((0,0,W,height))
        im.paste(fx.apply(scene,events,t,previous,cache),(0,0))
        previous = scene
        d = ImageDraw.Draw(im)
    if not (cast and V):d.rectangle((0, 820 if V else 535, W, H), K)
    if events:
        height = 820 if V else 535
        scene = im.crop((0,0,W,height))
        im.paste(fx.apply(scene,events,t,previous,cache),(0,0))
        previous = scene
        d = ImageDraw.Draw(im)
    if not (cast and V):
        d.rectangle((0, 820 if V else 535, W, 827 if V else 542), Y if g else B)
        words(('' if t < times[j] or (q >= 1 and not row.get('holdCaption')) else row.get('before', '') if early else row.get('caption', lines[j])), x, 931 if V else 622, 596 if V else 1190, 56 if V else 62, Y if g else B)
    encoder.stdin.write(im.tobytes())
encoder.stdin.close()
if encoder.wait():
    raise RuntimeError('video encode failed')
