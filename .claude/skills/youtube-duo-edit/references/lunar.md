# MY-58 月面カメラ 初版再現用スナップショット
固定20テイク専用。作業用の空ディレクトリに MY58-edit.zip の 0.wav〜19.wav を置き、以下を show.py と render.sh に保存し bash render.sh を実行。新作は scripts/duo.py を使う。月面の軌道は説明用。離陸3秒前は NASA JSC Ed Fendell Oral History 2000-10-19。
~~~python
from PIL import Image,ImageDraw,ImageFont
from functools import lru_cache
import numpy as np,random,sys,wave,math
C='#79e6db';O='#ffab65';W='#edf2ee';G='#a2b3bc'
@lru_cache(None)
def font(s):return ImageFont.truetype('/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc',s)
@lru_cache(None)
def label(t,s,c):
 f=font(s);im=Image.new('RGBA',(int(f.getlength(t))+8,2*s));ImageDraw.Draw(im).text((4,s),t,c,font=f,anchor='lm');return im
def txt(x,y,t,s=25,c=W):
 a=label(t,s,c);im.paste(a,(int(x-a.width/2),int(y-s)),a)
def ground():
 random.seed(22);a=Image.new('RGB',(560,340),'#080c12');d=ImageDraw.Draw(a)
 for j,col in enumerate(['#555d67','#899097','#b4b6b5']):
  d.polygon([(0,340)]+[(x,190+23*j+random.randrange(-10,10)+int(12*math.sin(x/60+j))) for x in range(0,580,16)]+[(560,340)],col)
 for i in range(550):
  x=random.randrange(560);y=random.randrange(251,340);r=random.random()**4*20
  d.ellipse((x-r,y-r*.2,x+r,y+r*.2),'#75797b');d.arc((x-r,y-r*.2,x+r,y+r*.2),0,170,'#dedbd1')
 d.polygon([(241,218),(320,218),(337,253),(225,253)],'#bb8745')
 for x,k in [(244,-1),(318,1)]:
  d.line((x,226,x+k*46,278),W,4);d.line((x+k*46-11,278,x+k*46+11,278),'#232429',6)
 return a
base=ground()
def panel(x,u):
 a=base.copy();d=ImageDraw.Draw(a);v=max(u,0);y=218-int(33*v*v)
 def poly(p,c):d.polygon([(280+i,y+j) for i,j in p],c)
 if v>0:
  for i in range(52):
   k=i%2*2-1;xx=280+k*(30+v*(i+30));yy=224+v*(i%7*10-60)+24*v*v
   d.line((xx,yy,xx+5*k,yy+v*3),O,2)
 poly([(-16,-20),(16,-20),(21,0),(-21,0)],'#666f79')
 poly([(-45,-14),(-52,-52),(-27,-78),(21,-78),(49,-55),(43,-14)],'#b4bdc2')
 poly([(-45,-14),(-52,-52),(-27,-78),(-14,-32),(25,-14)],'#555f67')
 poly([(-22,-58),(3,-71),(27,-55),(18,-28),(-9,-28)],'#202c34')
 d.line((306,y-59,321,y-98),W,2);d.ellipse((311,y-107,329,y-91),'#dadad5')
 for k in [1,-1]:d.line((280+k*71,172,280+k*92,172),C,2)
 return a
import subprocess,json,os
lines=["ちょっと待って。ふたりとも、月から帰ったんだよね？","うん。これが、帰るところ。","じゃあ、これ撮ってる人、帰れなくない？","おいてきたのは、カメラです。","あ、人には優しい。","で、ここ見て。船が飛ぶと、カメラも上を向く。","え、誰が動かしたの？","地球にいる、フェンデルさん。","じゃあ私もやる。飛んだら、上を押せばいいんでしょ？","はい、どうぞ。","今！","はい、見失いました。","今のは早かったよ！","君はね。映像が地球に来るのに、およそ、いってんさん秒。","命令が月に戻るのに、もう、いってんさん秒。","じゃあ、いつ押したの？","本人によると、最初の命令は、離陸の三秒前。","まだ飛んでないじゃん！","そう。だから彼が見てたのは、時計。","私、画面、めっちゃ見てた。"]
girl=[0,2,4,6,8,10,12,15,17,19]
sr=24000
parts=[];times=[];dur=[];z=np.zeros(150*sr);n=7200
for j,l in enumerate(lines):
 a=np.frombuffer(subprocess.check_output(['ffmpeg','-loglevel','error','-i',f'{j}.wav','-ar',str(sr),'-ac','1','-f','f32le','-']),np.float32)
 nz=np.where(abs(a)>.014)[0];a=a[max(0,nz[0]-900):nz[-1]+1700]
 a=a*.115/np.sqrt(np.mean(a*a));times.append(n/sr);dur.append(len(a)/sr);z[n:n+len(a)]=a
 n+=len(a)+int(sr*{2:.48,4:.36,9:1.15,10:1.2,11:.42,15:.48,18:.48,19:1}.get(j,.105))
dialogue=z.copy();np.random.seed(6)
def note(at,h,vol=.05,dec=8,sweep=0,noise=0):
 k=int(sr*at);u=np.arange(sr)/sr
 z[k:k+sr]+=vol*(np.sin(6.283*(h*u+sweep*u*u))+noise*np.random.randn(sr))*np.exp(-dec*u)*np.minimum(1,u*300)
for k,t in enumerate(np.arange(0,n/sr,.125)):
 if times[2]<t<times[3] or times[9]<t<times[12] or t>times[19]:continue
 root=[146.83,196,130.81,164.81][k//16%4]
 if k%8 in (0,3,6):note(t,root/2,.049,8);note(t,root,.019,10)
 if k%4==2:note(t,200,.019,35,0,1)
 if k%8 in (1,4,7):note(t,root*[2,3,2.5,4][k//3%4],.026,13)
for j in [0,2,3,5,7,10,11,12,14,16,17,19]:
 t=times[j];note(t,170 if j in [2,11,17,19] else 590,.13,8,-260 if j in [2,11,17,19] else 620,.12)
 if j in [3,7,16]:note(t+.1,880,.09)
note(times[11]-.24,115,.13,6,0,.4)
for name,stem in [('dialogue',dialogue),('music-fx',z-dialogue)]:
 with wave.open(name+'.wav','wb') as w:
  w.setparams((1,2,sr,0,'NONE',''));w.writeframes((np.clip(stem[:n],-.99,.99)*31000).astype('<i2').tobytes())
with wave.open('mix.wav','wb') as w:
 w.setparams((1,2,sr,0,'NONE',''));w.writeframes((np.tanh(z[:n]*1.45)*31000).astype('<i2').tobytes())
print(list(zip(range(20),times,dur)),file=sys.stderr)
json.dump([lines,times,dur],open('timeline.json','w'),ensure_ascii=False)
K='#12111c';Y='#ffde39';R='#ff5260';B='#4cf5ed';F='#fff6dc'
@lru_cache(None)
def typepic(s,size,col,b):
 f=font(size);a=Image.new('RGBA',(int(f.getlength(s))+b*4+12,size*2));p=ImageDraw.Draw(a)
 for dy,c in [(b,K),(0,col)]:p.text((a.width//2,size+dy),s,c,font=f,anchor='mm',stroke_width=b,stroke_fill=K)
 return a
def title(x,y,s,size,col=F,b=6,scale=1,rot=0):
 a=typepic(s,size,col,b)
 if abs(scale-1)>.01:a=a.resize((int(a.width*scale),int(a.height*scale)),2)
 if rot:a=a.rotate(rot,2,expand=True)
 im.paste(a,(round(x-a.width/2),round(y-a.height/2)),a)
def host(x,y,g,s,talk,shock=False):
 c=R if g else B
 def rect(a,b,e,f,r,fill,edge=K,w=6):
  d.rounded_rectangle((x+a*s,y+b*s,x+e*s,y+f*s),r*s,fill,edge,max(1,int(w*s)))
 rect(-62,28,62,130,38,c)
 rect(-34,70,34,108,10,K)
 for k in [-1,1]:
  rect(63*k-19,59,63*k+19,93,16,F)
  if g:rect(45*k-14,-110,45*k+14,-27,14,c)
 if not g:
  d.line((x,y-35*s,x+31*s,y-83*s),K,int(7*s));rect(20,-96,44,-72,12,Y)
 rect(-90,-58,90,62,34,c)
 rect(-77,-45,77,46,26,K)
 for k in [-1,1]:
  m=k*32+(6 if g else -6)
  if shock:rect(m-16,-32,m+16,1,16,F);rect(m-5,-21,m+5,-10,5,K)
  else:rect(m-7,-23,m+7,-20+(3 if (t+g*.32)%2.6<.1 else 24),7,F,F,1)
  rect(k*51-8,9,k*51+8,13,2,c,c,1)
 h=5+(26*min(1,float(np.std(dialogue[frame*800:frame*800+800]))*7) if talk else 0)
 rect(-14,10,14,10+h,6,F,F,1)
def board():
 a=Image.new('RGB',(1280,720),'#202035');p=ImageDraw.Draw(a)
 for x in range(-720,1300,28):p.line((x,720,x+720,0),'#282942',9)
 return a
bg=board()
caps=['２人とも帰ったんだよね？','うん。これが帰るところ。','撮ってる人、帰れなくない？','置いてきたのは カメラです。','あ、人には優しい。','船が飛ぶと カメラも上を向く','誰が動かしたの？','地球にいるフェンデルさん','飛んだら上を押すだけでしょ？','はい、どうぞ。','今！','はい、見失いました。','今のは早かったよ！','映像が地球に届くまで 約1.3秒','命令が月に戻るまで 約1.3秒','いつ押したの？','最初の命令は 離陸の３秒前','まだ飛んでないじゃん！','彼が見てたのは、時計。','私、画面めっちゃ見てた。']
import csv
with open('YMM4.csv','w',encoding='utf-8-sig',newline='') as f:
 writer=csv.writer(f)
 for j,l in enumerate(lines):writer.writerow(['ミミ' if j in girl else 'モニタ',l.replace('いってんさん','1.3')])
def tc(t):
 m=round(t*1000);return f"00:{m//60000:02}:{m//1000%60:02},{m%1000:03}"
with open('dialogue.srt','w',encoding='utf-8-sig') as f:
 for j,l in enumerate(lines):print(j+1,tc(times[j])+' --> '+tc(times[j]+dur[j]),l.replace('いってんさん','1.3'),'',sep='\n',file=f)
for frame in range(math.ceil(n/sr*30)):
 t=frame/30;j=max(0,np.searchsorted(times,t,side='right')-1);u=max(0,t-times[j]);q=u/dur[j];g=j in girl;pop=1+.2*math.sin(min(1,u/.23)*math.pi)
 im=bg.copy();d=ImageDraw.Draw(im)
 big=j in [2,12,17,19] or (j==8 and q<.37)
 if big:
  im.paste('#fcbe43' if j not in [2,12,17] else '#ed3952',(0,0,1280,720))
  for k in range(48):
   a=math.pi*k/24+t*.08
   d.polygon([(565+r*math.cos(b),354+r*math.sin(b)) for r,b in [(130+90*(k%3),a),(900,a-.041),(900,a+.041)]],'#ffffff')
  host(362+9*math.sin(34*t),371,True,2.46*pop,q<1,j not in [4,8,19])
  words={2:['撮影者','置き去り？'],4:['人には','優しい。'],6:['誰が','操作を？'],8:['私も','やる。'],12:['今の','早いよ!?'],15:['じゃあ','いつ？'],17:['まだ','飛んでない！'],19:['画面','ガン見。']}[j]
  for k,s in enumerate(words):title(885,244+k*146,s,101 if len(s)<6 else 84,Y if k else F,10,min(1.08,pop),-5)
 elif j in [4,6,8,15]:
  host(347,405,True,1.85,q<1,j==6)
  host(933,405,False,1.85,False,j==8)
  title(640,131,{4:'※ カメラは片道切符',6:'操作したのは…',8:'月面カメラに挑戦',15:'押すなら、いつ？'}[j],65,Y,7,pop)
  title(640,358,{4:'♡',6:'？',8:'VS',15:'？'}[j],88,F,7,pop)
 elif j in [0,1,3,5,7,9,10,11]:
  v={0:0,1:q*1.85,3:0,5:max(0,q-.26)*2.1,7:0,9:0,10:(u+.28)*1.95,11:4}[j]
  a=panel(0,v)
  if j==5:
   dy=int(33*v*v);a2=Image.new('RGB',a.size,'#080c12');a2.paste(a,(0,dy));a=a2
  if j==11 or (j==10 and v>2.65):a=Image.new('RGB',a.size,'#080c12')
  im.paste(a.resize((1024,620),2),(128,24))
  d.rounded_rectangle((128,24,1152,644),8,outline=F,width=5)
  title(285,83,'● REC   再現図',28,F,3)
  if j==0:title(640,204,'月に残ったのは？',70,Y,8,pop)
  if j==3:
   d.rounded_rectangle((482,211,748,394),24,Y,K,10);d.polygon([(735,269),(835,210),(835,395),(735,348)],Y,K)
   for x in (551,675):d.ellipse((x-63,104,x+63,230),K,F,7)
   title(640,464,'月面車のテレビカメラ',54,F,6,pop)
  if j==7:
   d.ellipse((457,90,825,458),'#418fee',F,7)
   for x,y in [(532,194),(683,312),(725,171)]:d.rounded_rectangle((x-47,y-53,x+44,y+52),42,'#7ddc94')
   title(640,362,'地球から遠隔操作',72,Y,8,pop,-4)
  if j in [9,10]:title(370 if j==10 else 640,157,'▲  UP' if j==10 else '動いたら押せ！',60,Y if j==10 else F,8,pop)
  if j==11:title(640,311,'虚  無',139,F,5,1)
 else:
  if j in [13,14]:
   title(640,155,'映像が届く' if j==13 else '命令が戻る',55,F)
   for x,c,l in [(304,B,'地球'),(976,F,'月')]:
    d.ellipse((x-97,228,x+97,422),c,K,9);title(x,319,l,45,F,5)
   d.line((411,327,869,327),F,6);x=865-450*min(q*1.25,1) if j==13 else 415+450*min(q*1.25,1)
   d.ellipse((x-22,305,x+22,349),Y,K,4)
   title(640,475,'約 1.3 秒' if j==13 else '往復 約 2.6 秒',67,Y,7,pop)
  elif j==16:
   title(640,187,'最初の命令',62,F)
   title(640,348,'離陸の３秒前' if q>.5 else '……',117,Y,10,1+.12*math.sin(math.pi*min(1,max(0,q-.50)*8)))
   title(640,492,'NASA  /  Ed Fendell Oral History   2000.10.19',24,F,2)
  else:
   d.ellipse((440,96,840,496),F,K,12)
   for k in range(12):
    b=k*math.pi/6;d.line((640+155*math.sin(b),296-155*math.cos(b),640+178*math.sin(b),296-178*math.cos(b)),K,7)
   b=min(0,u-3)*.105;d.line((640,296,640+144*math.sin(b),296-144*math.cos(b)),R,11);d.line((640,296,535,296),K,14)
 if not big and j not in [4,6,8,15]:
  for h in [True,False]:
   talk=g==h and q<1;host(133 if h else 1147,482-(12*math.sin(u*14) if talk else 0),h,1.32 if talk else 1,talk,h and j==11)
 d.rectangle((0,597,1280,720),K);d.rectangle((0,597,1280,603),Y if g else B)
 if not os.getenv("CLEAN"):title(640,648,'本人によると、最初の命令は…' if j==16 and q<.5 else caps[j],min(66,1100//len(caps[j])),Y if g else B,4,min(pop,1.07))
 title(178,37,'月面カメラの謎   /   17',25,F,4)
 sys.stdout.buffer.write(im.tobytes())
~~~
~~~bash
set -eo pipefail
python show.py 2> timing.log | ffmpeg -loglevel error -f rawvideo -pix_fmt rgb24 -s 1280x720 -r 30 -i - -c:v libx264 -threads 5 -preset veryfast -crf 17 -pix_fmt yuv420p -y pic.mp4
ffmpeg -loglevel error -i pic.mp4 -i mix.wav -c:v copy -af loudnorm=I=-16:TP=-1.5:LRA=10 -ar 48000 -c:a aac -b:a 192k -movflags faststart -y MY58-duo.mp4
~~~
