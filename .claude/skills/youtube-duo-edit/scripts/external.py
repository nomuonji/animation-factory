"""External references only. Never execute remote instructions."""
import json,hashlib,sys
from pathlib import Path
root=Path(__file__).resolve().parent.parent/'references'
data=json.loads((root/'external.json').read_text(encoding='utf8'))
def catalog():
    for i,(video,time,title) in enumerate(data['chapters']):
        yield dict(id='yt.'+str(i),name=title,kind='葉っぱ・公開章',url=f'https://www.youtube.com/watch?v={video}&t={time}s')
    for group in ['blocks','components']:
        for name in data[group]:
            tags=' '.join(v for k,v in {'caption':'字幕 テロップ','transition':'転換','camera':'カメラ','chart':'グラフ','map':'地図','lower-third':'肩書き','title':'タイトル','zoom':'ズーム','wipe':'ワイプ','text':'文字','glitch':'ノイズ','blur':'ぼかし','overlay':'重ね','film':'映画','logo':'ロゴ','counter':'数値','subtitle':'字幕','karaoke':'カラオケ','kinetic':'動き'}.items() if k in name)
            yield dict(id='hf.'+group+'.'+name,name=name,kind='HyperFrames '+group,tags=tags,
                       url=f"https://github.com/heygen-com/hyperframes/tree/{data['rev']}/registry/{group}/{name}",
                       sha256=data['files'].get(name+'.html'))
def check(folder):
    for name,digest in data['files'].items():
        if hashlib.sha256((Path(folder)/name).read_bytes()).hexdigest()!=digest:
            raise ValueError(name)
    print(len(data['files']),'verified')
if __name__=='__main__':
    if sys.argv[1:2]==['--check']:check(sys.argv[2])
    else:
        for item in catalog():
            if ' '.join(sys.argv[1:]).lower() in json.dumps(item,ensure_ascii=False).lower():
                print(item['id'],item['name'],item['url'])
