"""Original hand-authored SVG artwork for editorial explainers. No traced or downloaded pictures.
All characters are simplified editorial representations, not official art.
SVG contains geometry only; Japanese labels are composed separately by the video renderer.
"""
import io, json, hashlib, subprocess as sp
from pathlib import Path
from functools import lru_cache
from PIL import Image
INK="#302c29"; SKIN="#e9b78f"; PAPER="#f7e4bd"; RED="#b04b40"; GREEN="#507568"; BLUE="#526b86"
def p(d,fill="none",stroke=INK,sw=3):
    return f'<path d="{d}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}"/>'
def e(x,y,rx,ry,fill,sw=3):
    return f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{fill}" stroke="{INK}" stroke-width="{sw}"/>'
def r(x,y,w,h,fill,rx=5):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{fill}" stroke="{INK}" stroke-width="3"/>'
def g(body,transform):
    return f'<g transform="{transform}">{body}</g>'
def svg(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="480" height="300" viewBox="0 0 480 300"><g stroke-linecap="round" stroke-linejoin="round">{body}</g></svg>'
def face(kind):
    coat="#596b60"; extra=""; eyes=""
    if kind=="zizek":
        hair=p("M94 123 Q70 79 94 63 L80 58 113 45 105 28 137 39 154 16 175 34 201 20 209 38 241 30 236 51 269 52 249 66 Q278 88 249 130 L235 97 216 75 190 66 161 73 135 65 118 95Z","#786b62")
        coat="#54505c"
        extra=p("M112 152 Q126 213 180 224 Q234 212 248 152 L224 171 205 161 180 174 151 161 132 171Z","#938477")+p("M133 176 l10 24 m9 -24 8 30 m13 -30 4 33 m14 -33 -2 29 m13 -31 -5 25 m17 -28 -8 24","none","#e2d6c5",2)+p("M232 284 L251 215 265 167 Q270 155 277 165 L276 205 293 185 Q303 181 304 192 L291 230 280 284Z",SKIN)
        eyes=p("M126 113 Q145 103 162 114 M197 114 Q215 103 233 113 M132 139 Q148 145 161 137 M198 137 Q215 145 229 137","none",INK,2)
    elif kind=="hegel":
        hair=p("M99 120 Q76 54 119 44 Q137 17 176 29 Q206 14 237 43 Q270 64 251 120 L234 79 213 53 Q173 83 125 71 L116 118Z","#82716b")
        coat="#655044"
        extra=p("M117 119 L110 157 132 167 139 132 M236 119 L244 155 224 166 217 132","#82716b")+p("M139 204 L180 231 218 203 204 285 180 259 153 285Z","#fff1d8")
    elif kind=="freud":
        hair=p("M100 113 Q85 58 125 45 Q170 18 222 43 Q264 57 250 113 L232 78 120 78Z","#d2c8b9")
        coat="#665952"; extra=p("M116 153 Q127 213 180 222 Q235 208 244 151 L218 174 184 164 145 173Z","#d8d0c5")+p("M170 213 L187 213 196 285 165 285Z",RED)
        eyes=e(148,125,22,17,"none",2)+e(213,125,22,17,"none",2)+p("M170 125 L191 125")
    elif kind=="lacan":
        hair=p("M98 123 Q78 61 121 42 Q159 22 195 42 Q238 30 260 73 L248 121 230 80 199 60 158 78 119 74Z","#817a71")
        coat="#61716b"; extra=p("M149 210 L180 238 207 210 194 283 169 283Z","#f7e8c8")+p("M109 243 Q155 217 180 247 Q205 219 251 243 L250 259 Q205 251 180 264 Q150 247 110 259Z",RED)
    elif kind=="levi":
        hair=p("M94 119 Q78 54 126 35 Q173 16 220 32 Q269 46 262 118 L242 87 231 67 204 106 201 67 165 109 170 64 133 96 116 128Z","#2b3035")
        coat="#52665e"; extra=p("M138 208 Q177 229 218 208 L202 255 178 247 160 261Z","#f0e7d4")
        eyes=p("M126 115 l34 7 m35 0 34 -7","none",INK,5)
    else:
        hair=p("M93 112 L84 68 108 72 107 43 135 52 143 25 164 43 187 24 208 44 235 31 231 59 260 57 252 86 267 102 237 118 222 75 202 99 188 63 161 104 152 65 121 107Z","#604739")
        coat="#708078"; extra=p("M143 210 L180 251 218 209 202 286 160 286Z","#e8d5ab")
    return p("M50 292 Q52 232 122 210 L145 195 214 195 240 211 Q306 236 311 292Z",coat)+p("M150 179 L146 217 Q180 238 212 216 L209 179Z",SKIN)+e(180,125,75,91,SKIN)+e(106,136,11,17,SKIN)+e(254,136,11,17,SKIN)+hair+p("M130 119 Q145 112 161 120 M199 120 Q215 112 230 119")+e(148,126,4,5,INK)+e(212,126,4,5,INK)+p("M180 127 L169 155 185 158 M161 181 Q178 175 197 181","none","#764d40",3)+eyes+extra+p("M78 279 Q91 246 117 240 M282 279 Q267 246 244 240","none",INK,2)
def person(x,y,coat=GREEN,sad=False):
    return g(p("M-35 78 Q-33 39 0 34 Q35 39 35 78Z",coat)+e(0,8,25,28,SKIN)+p("M-25 7 Q-33 -22 0 -25 Q31 -26 25 6 L12 -7 -7 7 -18 -7Z","#584538")+e(-8,8,2,3,INK)+e(8,8,2,3,INK)+p("M-8 24 Q0 15 8 24" if sad else "M-8 17 Q0 26 8 17"),f"translate({x} {y})")
def arrow(x1,y1,x2,y2,color=RED):
    import math
    a=math.atan2(y2-y1,x2-x1); a1=a+2.65;a2=a-2.65
    return p(f"M{x1} {y1} L{x2} {y2} M{x2+15*math.cos(a1):.1f} {y2+15*math.sin(a1):.1f} L{x2} {y2} L{x2+15*math.cos(a2):.1f} {y2+15*math.sin(a2):.1f}","none",color,5)
def envelope(x,y):
    return g(r(0,0,94,62,PAPER)+p("M0 3 L47 40 94 3 M0 59 L32 31 M94 59 L62 31"),f"translate({x} {y})")
def heart(x,y):
    return g(p("M0 16 C-36 -6 -24 -34 0 -16 C24 -34 36 -6 0 16Z",RED),f"translate({x} {y})")
def phone():
    return r(164,23,151,254,"#51555a",15)+r(176,42,127,210,"#f7e9d0",5)+e(240,264,7,7,"#d6c7ae")
def note(x,y,fill=PAPER):
    return r(x,y,96,58,fill,9)+p(f"M{x+12} {y+17} h70 m-70 15 h50","none","#716357",3)
def scene(key):
    if key in {"levi","eren","zizek","hegel","lacan","freud"}: return g(face(key),"translate(60 0)")
    if key=="pair":return g(face("levi"),"translate(-4 54) scale(.78)")+g(face("eren"),"translate(201 54) scale(.78)")
    if key=="fork":
        return person(240,53,"#66776e")+p("M240 136 v25 M240 161 Q155 161 108 219 M240 161 Q325 161 372 219","none",INK,4)+arrow(108,205,108,231)+arrow(372,205,372,231,GREEN)+person(108,244,BLUE)+person(345,244,GREEN)+person(402,244,GREEN)
    if key=="unknown":
        return p("M54 263 L185 123 240 158 293 123 426 263Z","#d8cdb3")+p("M240 260 L240 162 M240 162 L96 60 M240 162 L384 60","none",INK,5)+e(96,53,34,34,"#d9b0a0")+p("M78 35 L114 71 M114 35 L78 71","none",RED,5)+e(384,53,34,34,"#ded3be")+p("M370 44 Q371 25 385 26 Q410 31 395 49 L385 60 M385 75 l0 1","none",INK,5)
    if key=="exam":
        return r(90,22,210,252,PAPER)+p("M115 64 h153 M115 94 h153 M115 125 h153 M115 155 h153 M115 185 h153 M115 215 h153","none","#928775",3)+p("M128 124 l18 18 35 -36","none",GREEN,7)+g(p("M0 0 L112 0 126 12 112 24 0 24 -24 12Z","#d8ab62")+p("M-24 12 L-9 7 -9 17Z",INK),"translate(322 216) rotate(-52)")
    if key=="message":return phone()+note(189,70,"#d8e4c6")
    if key=="thanks":return person(86,160,BLUE)+person(390,160,GREEN)+phone()+note(189,70,"#d8e4c6")+heart(240,190)
    if key=="debt":return person(86,160,BLUE,True)+phone()+note(189,70,"#e5b7a5")+e(385,185,43,43,"#d9ad67")+p("M385 153 v65 M399 166 Q369 151 370 181 Q370 191 397 192 Q408 217 371 207","none",INK,4)
    if key=="rejection":return person(240,118,"#967263",True)+envelope(193,165)+p("M172 34 l-15 -17 M308 34 l15 -17 M240 27 v-23","none",RED,4)
    if key in {"hope","regret"}:
        return person(240,55,"#967263",True)+envelope(193,109)+arrow(240,183,240,210,GREEN if key=="hope" else RED)+(person(185,231,BLUE)+person(295,231,GREEN)+heart(240,232) if key=="hope" else person(240,230,BLUE,True)+p("M118 203 l-8 26 m18 -38 -8 26 m260 -14 -8 26 m18 -38 -8 26","none",BLUE,4))
    if key=="train":
        return r(65,55,350,151,"#e1dfd2",18)+r(80,69,130,83,"#a9c2c1")+r(230,69,62,83,"#a9c2c1")+r(310,69,90,83,"#a9c2c1")+p("M65 165 h350","none",BLUE,8)+e(143,210,22,22,"#5b5a5a")+e(345,210,22,22,"#5b5a5a")+person(99,196,RED)+person(382,196,BLUE)+p("M131 215 Q240 270 350 215","none",RED,3)
    if key=="rings":return person(128,116,RED)+person(352,116,BLUE)+e(222,207,47,47,"none",10)+e(270,207,47,47,"none",10)+heart(240,83)
    if key=="owl":
        return e(240,137,120,120,"#e8ba83")+p("M0 253 Q145 202 480 252 L480 300 0 300Z","#787065")+e(240,193,57,75,"#97764e")+p("M195 131 L182 83 225 109 255 109 297 83 285 131Z","#806347")+e(210,145,30,36,"#d8bc84")+e(270,145,30,36,"#d8bc84")+e(210,145,14,18,"#e8a24e")+e(270,145,14,18,"#e8a24e")+e(210,145,5,9,INK)+e(270,145,5,9,INK)+p("M227 171 L253 171 240 192Z","#c08142")+p("M196 180 Q158 227 200 245 M284 180 Q322 227 280 245","none",INK,7)+r(154,261,172,28,"#914e49")+p("M215 254 v10 M265 254 v10","none",INK,4)
    if key=="script":return r(95,30,191,240,PAPER)+p("M119 61 h140 M119 85 h140 M119 109 h140 M119 133 h140 M119 157 h140 M119 181 h140","none","#928775",3)+r(270,140,126,98,"#50525b")+p("M270 140 L283 109 410 109 396 140Z","#d1d5d0")+p("M301 111 l-10 28 M342 111 l-10 28 M384 111 l-10 28","none",INK,8)
    if key=="stage":return r(61,38,358,240,"#5e4c52")+p("M62 38 H418 L418 78 Q382 126 370 211 L345 38 M62 38 L137 38 110 211 Q96 126 62 78Z",RED)+person(183,163,BLUE)+person(298,163,GREEN)+p("M240 39 L159 236 320 236Z","#e9d9a8","none",0)
    if key=="judgment":
        return p("M240 49 V247 M155 248 H325 M100 96 H380 M100 96 L63 179 H137Z M380 96 L343 179 H417Z","none",INK,5)+e(100,181,46,13,"#a7b3b0")+e(380,181,46,13,"#d4a786")+e(240,50,12,12,"#ceaa66")
    if key=="phone":return phone()+note(189,65,"#a9bfcc")+note(189,139,"#ddbd96")+p("M129 232 Q99 212 111 169 L137 187 145 139 Q152 130 157 143 L155 237Z",SKIN)
    raise ValueError("unknown essay SVG "+key)
LABELS={"levi":"リヴァイ｜作品の人物（模式画）","eren":"エレン｜作品の人物（模式画）","zizek":"スラヴォイ・ジジェク｜現代の思想家","hegel":"G.W.F. ヘーゲル｜ドイツ観念論","freud":"ジークムント・フロイト｜精神分析","lacan":"ジャック・ラカン｜精神分析","pair":"リヴァイとエレン｜模式画","fork":"選択肢の模式画","unknown":"選ばなかった道は不明","exam":"試験問題","message":"同じメッセージ","thanks":"感謝として読む","debt":"借金の催促として読む","rejection":"第一志望の不合格","hope":"仮想の未来 A","regret":"仮想の未来 B","train":"偶然の出会い","rings":"結婚した二人","owl":"ミネルヴァのフクロウ","script":"脚本のある映画","stage":"即興の芝居","judgment":"結果と判断を区別","phone":"自分の欲望"}
def load_art(job,root):
    out=root/'editor-output'/'illustrations';out.mkdir(parents=True,exist_ok=True)
    images={};manifest={}
    for k in sorted({row['illustration'] for row in job['dialogue'] if row.get('illustration')}):
        raw=svg(scene(k)).encode("utf-8")
        path=out/(k+'.svg');path.write_bytes(raw)
        png=sp.check_output(['ffmpeg','-v','error','-c:v','librsvg','-i',str(path),'-frames:v','1','-f','image2pipe','-vcodec','png','-'])
        im=Image.open(io.BytesIO(png)).convert('RGBA')
        if im.size!=(480,300) or not im.getchannel('A').getbbox():raise ValueError('bad SVG '+k)
        images[k]=im
        manifest[k]={"label":LABELS[k],"origin":"hand-authored vector geometry; no reference image or tracing","sha256":hashlib.sha256(raw).hexdigest()}
    (out/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2))
    return images
