"""Build the stock from implementation files. Search or export without a server."""
import argparse, json, re
from pathlib import Path
from fx import KEYS,LABELS,SOUNDS
root=Path(__file__).resolve().parent.parent/'references'
def read(name):
    return json.loads((root/(name+'.json')).read_text(encoding='utf8'))
def build():
    db=read('evidence')
    refs={x['id'] for x in db['sources']}
    rows=[]
    def add(key,name,group,goal,clip,start,length,config,**extra):
        rows.append(dict(id=key,name=name,group=group,goal=goal,clip=clip,start=round(start,3),duration=round(length,3),config=config,**extra))
    names=dict(re.findall(r'^- [0-9]+ (\w+) (.+)$',(root/'fx.md').read_text(encoding='utf8'),re.M))
    for i,key in enumerate(KEYS+SOUNDS):
        j=min(i//8,5)
        e={'at':0,'fx' if i<40 else 'sound':key}
        if 8<=i<16:e['text']='見出し'
        add(('fx.' if i<40 else 'se.')+key,LABELS.get(key,names[key]),['カメラ','文字','注目','画調','転換','効果音'][j],['視点移動・強調','発話の強調','視線誘導','感情・時間の変化','場面をつなぐ','動作の合図'][j],'FX56',1.5*i,1.5,e)
    mixes=read('recipes')
    for i,key in enumerate(mixes):
        label=re.search(r'\d\d '+key+r' ([^、。]+)',(root/'fx.md').read_text(encoding='utf8')).group(1)
        add('mix.'+key,label,'組合せ',label,'MIX12',2*i,2,{'at':0,'recipe':key})
    t=0
    shots=read('cuts')
    for item in db['studies']:
        s=item.copy()
        key=s.pop('id')
        assert set(s['sources'])<=refs and s['sources']
        length=sum(round(x['dur']*30) for x in shots[key])/30
        add('edit.'+key,s.pop('name'),'編集',s.pop('goal'),'Edit08',t,length,shots[key],**s)
        t+=length
    from external import catalog
    lookup={i['id']:i for i in catalog()}
    for i,(name,key,words,origin) in enumerate(read('tv')):
        src=lookup['yt.'+str(origin) if isinstance(origin,int) else 'hf.components.'+origin]
        db['sources'].append(dict(id=src['id'],title=src['kind']+' / '+src['name'],url=src['url']))
        add('tv.'+key,name,'外部参考・自作',name,'TV10',i*2,2,dict(at=0,dur=2,fx=key,text=words),
            sources=[src['id']],evidence='公開章から着想' if isinstance(origin,int) else '外部コードの動作原理を独自実装')
    ids={r['id'] for r in rows}
    assert len(ids)==len(rows) and set(shots)=={r['id'] for r in db['studies']}
    for trial in db['trials']:
        assert trial['id'] in ids and all(k in trial for k in ('date','work','variant','metric','result','decision'))
    for row in rows:
        row['trials']=[trial for trial in db['trials'] if trial['id']==row['id']]
        row.setdefault('evidence','自作・効果未検証')
        row['implementation']='scripts/edit.py' if row['group']=='編集' else 'scripts/fx.py'
    return dict(reviewed=db['reviewed'],sources=db['sources'],items=rows)
if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('query',nargs='?',default='')
    ap.add_argument('--json',action='store_true')
    ap.add_argument('--research',action='store_true')
    args=ap.parse_args()
    data=build()
    data['items']=[r for r in data['items'] if args.query.lower() in json.dumps(r,ensure_ascii=False).lower() and (not args.research or r.get('sources'))]
    if args.json: print(json.dumps(data,ensure_ascii=False,indent=1))
    else:
        for r in data['items']:print(r['id'],r['name'],r['goal'],r['evidence'],r['clip'],r['start'])
