"""Build a self-contained searchable gallery beside the three rendered reels."""
from stock import build
from pathlib import Path
import json, base64
db=build()
from external import catalog
db['external']=list(catalog())
media={key:base64.b64encode(Path(key+'.mp4').read_bytes()).decode() for key in {r['clip'] for r in db['items']}}
page="""<!doctype html><html lang=ja><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1"><title>演出ストック</title>
<style>
*{box-sizing:border-box}body{background:#11141b;color:#f5f6f8;font:15px/1.65 system-ui;margin:0 auto;max-width:1250px;padding:22px}header{display:flex;align-items:baseline;gap:20px;margin-bottom:20px}h1,h2{margin:0;letter-spacing:.04em}small,a,#count{color:#73ebcd}main{display:grid;grid-template-columns:34% 1fr;gap:24px}button,input,select{border:1px solid #424856;border-radius:8px;background:#202530;color:inherit;font:inherit;padding:10px;cursor:pointer}input{width:100%}select{width:100%;margin:8px 0}nav{display:grid;gap:5px;max-height:72vh;overflow:auto}nav button{text-align:left;display:flex;align-items:center;justify-content:space-between}button.active,button:hover{border-color:#74edc7;background:#193932}video{width:100%;display:block;aspect-ratio:16/9;background:black;border-radius:12px}section{min-width:0}article{margin-top:12px}h3{font-size:12px;letter-spacing:.1em;margin-bottom:2px;color:#adc1d0}p{margin:0 0 8px}pre{overflow:auto;font-size:13px;padding:14px;background:#202530}#play{background:#80eed6;color:#101c27;float:right;font-weight:700}summary{cursor:pointer}a{display:inline-block;margin-right:16px}#controls{margin-top:12px}@media(max-width:760px){body{padding:12px}main{grid-template-columns:1fr}nav{max-height:160px}header{margin:0 0 10px}h1,h2{font-size:21px}}
</style>
<header><h1>演出ストック</h1><small>EDIT LIBRARY　/　2026.12</small></header>
<main><aside><input id=q placeholder="目的・手法・IDで検索" aria-label="検索"><select id=sel aria-label="分類"></select><div id=count></div><nav></nav><details><summary>外部の候補を探す（488件）</summary><input id=outside placeholder="字幕・転換・zoom"><div id=links style="max-height:45vh;overflow:auto"></div></details></aside>
<section><video playsinline controls></video><div id=controls><button id=play>この演出を再生</button><small id=meta></small><h2 id=title></h2></div><article></article></section></main>
<script>
const db=DATA,files=MEDIA, el=x=>document.querySelector(x),v=el('video'),nav=el('nav'),sel=el('#sel'),q=el('#q');
let clip='',active,stopAt=0;
function node(tag,txt,parent){const n=document.createElement(tag);n.textContent=txt;parent.append(n);return n}
for(let group of ['すべて',...new Set(db.items.map(r=>r.group))])node('option',group,sel)
function pick(r,play){
active=r;v.pause();v.onloadedmetadata=null;if(clip!==r.clip){clip=r.clip;v.src='data:video/mp4;base64,'+files[clip]}
stopAt=r.start+r.duration;const seek=()=>{v.currentTime=r.start+.005};if(v.readyState)seek();else v.onloadedmetadata=seek;
el('#meta').textContent=r.id+'　/　'+r.duration.toFixed(2)+'秒';el('#title').textContent=r.name;
const art=el('article');art.replaceChildren();
for(let [k,label] of [['goal','目的'],['evidence','根拠の種類'],['finding','確認できたこと'],['use','使いどころ'],['avoid','注意点'],['test','比較方法']])if(r[k]){node('h3',label,art);node('p',r[k],art)}
for(let id of r.sources||[]){let s=db.sources.find(x=>x.id===id);let link=node('a',s.title,art);link.href=s.url;link.target='_blank';link.rel='noopener'}
node('h3','自作での効果検証',art);node('p',r.trials.length?JSON.stringify(r.trials):'未測定',art);
let det=node('details','',art);node('summary','設定例　'+r.implementation,det);node('pre',JSON.stringify([r.config].flat(),null,2),det);
for(let b of nav.children)b.classList.toggle('active',b.dataset.id===r.id);
if(play)v.play().catch(()=>{});
}
function filter(){
let rows=db.items.filter(r=>(sel.selectedIndex===0||sel.value===r.group)&&JSON.stringify(r).toLowerCase().includes(q.value.toLowerCase())).reverse();
nav.replaceChildren();el('#count').textContent=rows.length+' / '+db.items.length+' 件';
for(let r of rows){let b=node('button',r.name,nav);b.dataset.id=r.id;node('small',r.group,b);b.onclick=()=>pick(r,true)}
if(rows.length)pick(rows[0],false);else v.pause()
}
function monitor(){if(!v.paused&&v.currentTime>=stopAt-.01)v.pause();requestAnimationFrame(monitor)}
const outside=el('#outside');
function links(){const a=el('#links');a.replaceChildren();for(const r of db.external){if(!JSON.stringify(r).toLowerCase().includes(outside.value.toLowerCase()))continue;const link=node('a',r.kind+' / '+r.name+(r.sha256?' ・ソース取得済':''),a);link.href=r.url;link.target='_blank';link.rel='noopener';node('br','',a)}}
outside.oninput=links;links();
el('#play').onclick=()=>pick(active,true);q.oninput=filter;sel.onchange=filter;filter();monitor()
</script></html>"""
Path('EditLibrary.html').write_text(page.replace('DATA',json.dumps(db,ensure_ascii=False).replace('</','<\\/')).replace('MEDIA',json.dumps(media)),encoding='utf8')
