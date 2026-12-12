"""Plain, printable editor reference sheet. No scripts, remote assets or embeds."""
from editors import items,source
from pathlib import Path
from html import escape
from itertools import groupby
def export():
    rows=list(items())
    sections=list(dict.fromkeys(r['group'] for r in rows))
    page="""<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>編集者の演出棚</title><style>
body{background:#f7f5ee;color:#172d2b;max-width:1060px;margin:auto;padding:4vw;font:16px/1.7 system-ui}h1{font-size:clamp(30px,6vw,58px);margin:0}a{color:#006350;text-underline-offset:4px}nav{display:flex;flex-wrap:wrap;gap:12px}nav a{background:#e0ebe2;padding:9px 16px;border-radius:4px;text-decoration:none}header{border-top:5px solid;padding-top:20px}small,b{color:#9c4320}h2{margin-top:40px;border-bottom:2px solid;padding-bottom:9px}article{display:grid;grid-template-columns:90px 2fr 3fr;gap:10px;border-bottom:1px solid #d4d5cd;padding:14px 0;break-inside:avoid}section{display:grid;grid-template-columns:1fr 1fr;gap:14px}div{background:white;padding:18px;border-left:4px solid #dd8957;break-inside:avoid}strong{display:block;margin-bottom:6px}p{max-width:850px}footer{margin-top:28px}@media(max-width:650px){section{grid-template-columns:1fr}article{grid-template-columns:68px 1fr}span{grid-column:2}}@media print{nav{display:none}body{font-size:11pt}h2{break-after:avoid}}
</style><header><small>EDITING NOTES　 /　 2026.12</small><h1>編集者の演出棚</h1><p>素材・配布セット 37件　／　編集講座 40章</p><p>タイトルから作者の配布元や該当の動画へ。ページ内検索で「落胆」「回想」「話者」などを探せます。素材本体の取得と編集ソフトでの動作確認は未実施です。利用前に配布元の最新条件をご確認ください。</p></header><nav>"""
    for i,s in enumerate(sections):page+=f'<a href="#s{i}">{escape(s)}</a>'
    page+='</nav><h2>場面から選ぶ</h2><section>'
    for line in source.read_text(encoding='utf8').splitlines():
        if line.startswith('- **'):
            _,name,note=line.split('**')
            page+=f'<div><strong>{escape(name)}</strong>{escape(note)}</div>'
    page+='</section>'
    for i,(section,group) in enumerate(groupby(rows,key=lambda r:r['group'])):
        page+=f'<h2 id="s{i}">{escape(section)}</h2>'
        if i==0:page+='<p>一覧が開いたら括弧内の語を検索。<a href="https://www.aomoya.com/howto/">導入手順</a>　<a href="https://www.aomoya.com/terms/">利用条件</a>　再配布不可。</p>'
        for r in group:
            page+='<article><b>'+r['id']+'</b><a target="_blank" rel="noopener" href="'+escape(r['url'])+'">'+escape(r['name'])+'</a><span>'+escape(r['goal'])+'</span></article>'
        page+='<a href="#">先頭に戻る</a>'
    Path('Editors.html').write_text(page+'</html>',encoding='utf8')
if __name__=='__main__':export()
