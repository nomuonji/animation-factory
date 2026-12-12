"""Read the human editing shelf without importing a rendering engine."""
from pathlib import Path
import html,sys,json
source=Path(__file__).resolve().parent.parent/'references/editors.md'
def items():
    section=''
    for line in source.read_text(encoding='utf8').splitlines():
        if line.startswith('## '):section=line[3:]
        if line.startswith('- ') and ' | ' in line:
            code,name,note,url=line[2:].split(' | ')
            yield dict(id=code,name=name,group=section,goal=note,url=url)
def free():
    import re
    rules=json.loads(source.with_name("free.json").read_text(encoding="utf8"))
    for row in items():
        for rule in rules["sources"]:
            if re.fullmatch(rule["ids"],row["id"]) and (row['id']=='P01' or row['url'].startswith('https://www.aomoya.com/templates/')):
                yield {**row,**{k:v for k,v in rule.items() if k!='ids'},'checked':rules['checked'],'status':'参照のみ・未導入'}
def main():
    args=sys.argv[1:]
    if '--research' in args:raise SystemExit('Use references/evidence.json for previous studies.')
    query=' '.join(a for a in args if not a.startswith('--')).lower()
    if '--sound' in args:
        bank=json.loads(source.with_name('SoundStock.json').read_text(encoding='utf8'))
        merged=[]
        for file in sorted(source.parent.glob('SoundStock*.json')):
            group=json.loads(file.read_text(encoding='utf8'))
            for item in group['assets']:
                row={**item,**{k:group[k] for k in ('author','terms','usage','checked')},'bank':file.stem}
                if query in json.dumps(row,ensure_ascii=False).lower():merged.append(row)
        bank={**bank,'assets':merged} if len({r['bank'] for r in merged} | {'SoundStock'})==1 else {'assets':merged}
        if '--json' in args:print(json.dumps(bank,ensure_ascii=False))
        else:

            for r in bank['assets']:
                print(r['bank'],r['author'],r['terms'],r['usage'],r['id'],r['name'],r['page'],r.get('alternative',''))
                for hit in r['uses']:print(hit['start'],hit['scene'],hit['action'])
        return
    rows=[r for r in (free() if '--free' in args else items()) if query in ' '.join(r.values()).lower()]
    if '--json' in args:print(json.dumps(dict(items=rows),ensure_ascii=False))
    else:
        for row in rows:print(*row.values())
if __name__=='__main__':main()
