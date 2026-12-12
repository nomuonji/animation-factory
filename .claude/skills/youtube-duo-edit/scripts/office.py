"""Original vector set for the two-host office sketch. No external assets."""
from PIL import ImageDraw
from math import sin, pi

def draw(im, row, u, q, t, font, host, speaking, vertical):
    d = ImageDraw.Draw(im)
    v = vertical
    w, h = im.size
    x = 329 if v else 640
    y = 345 if v else 257
    scene = row['stage']
    ink, paper, blue, red, green = '#192034','#fffaf0','#3169d2','#ee5550','#0b7466'
    cue = row.get('reveal',0)
    progress = min(1,max(0,(q-cue)*6))
    def box(a,b,c,e,fill,r=14,edge=None):
        d.rounded_rectangle((a,b,c,e),r,fill,edge,4)
    def txt(a,b,s,size=32,color=ink):
        d.text((a,b),s,font=font(size),anchor='mm',fill=color)
    def people(small=True):
        for a in (True,False):
            talk = a == speaking and q < 1
            k = -1 if a else 1
            distance = (155 if v else 458) if small else (157 if v else 322)
            scale = (1.05 if v else 1.29) if small else (1.4 if v else 1.82)
            host(x+k*distance,(696 if small else 575) - (0 if v else (355 if small else 264)) - (sin(13*u)*9 if talk else 0),a,scale,talk)
    evening = scene in ('weeks','empty','credits')
    sky = '#33385b' if evening else '#a3d9e2'
    im.paste(sky,(0,0,w,h))
    floor = 697 if v else 420
    for j in range(17):
        left = j*93-40
        top = floor-130-(j*79)%209
        box(left,top,left+82,floor,'#50577b' if evening else '#87b8c9',2)
        for py in range(top+14,floor,34):
            for px in range(left+10,left+78,25):
                box(px,py,px+12,py+14,'#ffd778' if evening and (px+py)%3 else sky,1)
    for k in range(0,w+1,320):
        d.rectangle((k,0,k+11,floor),'#486377')
    d.rectangle((0,floor,w,h),'#a46546')
    d.rectangle((0,floor,w,floor+14),'#ffcd8f')
    if scene in ('desk','credits'):
        people(False)
        for k in (-1,1):
            a = x+k*(157 if v else 322)
            box(a-116,floor-58,a+116,floor+45,ink,12)
            box(a-104,floor-47,a+104,floor+34,'#465368',7)
            txt(a,floor-8,'◆',24,paper)
        if scene=='desk':
            box(x-230,y-217,x+230,y-139,ink)
            txt(x,y-181,row.get('sign','業務中'),40,paper)
        else:
            box(x-235,y-238,x+235,y-123,paper)
            txt(x,y-205,'本日の成果物',27,green)
            txt(x,y-158,'資料完成   ✓   × ２',34)
        return
    if scene in ('weeks','empty'):
        for j,k in enumerate((-1,1)):
            a=x+k*(150 if v else 265)
            box(a-78,floor-126,a+78,floor+30,'#232e46',30)
            box(a-65,floor-112,a+65,floor-25,'#465674',25)
            box(a-105,floor+9,a+105,floor+43,'#202139')
        box(x-264,y-183,x+264,y-12,paper,18)
        if scene=='empty':
            txt(x,y-133,'第１会議室',29,blue)
            txt(x,y-67,'出席者　０名',52)
        else:
            week=min(3,int(q*4))
            txt(x,y-135,f'４月 {1+7*week}日（水）   14:00',30,blue)
            txt(x,y-67,'定例会議' if q<cue else '出席者　０名',48)
            for j in range(4):
                box(x-108+j*57,y+1,x-64+j*57,y+10,red if j<=week else ink,4)
        return
    people()
    a,b=x-275,y-192
    box(a+9,b+10,a+559,b+401,ink,24)
    box(a,b,a+550,b+391,paper,24)
    if scene in ('ping','message','invite'):
        is_invite=scene=='invite'
        txt(x,b+51,'予定への招待' if is_invite else '社内チャット',34,blue)
        box(a+26,b+98,a+524,b+276,'#e1ecef')
        if is_invite:
            txt(x,b+143,'毎週水曜  14:00',30,green)
            txt(x,b+222,'ミミ  ＋  モニタ',44)
            txt(x,b+327,'参加者  ２名',32,ink)
        else:
            txt(x,b+142,'部長  ・  たった今',28,green)
            txt(x,b+219,'新着メッセージ  １件' if scene=='ping' else '最近、２人で何やってるの？',32)
            txt(x,b+325,'未読' if scene=='ping' else '既読 ２',27,red)
        return
    txt(x,b+43,'水曜日    /    業務予定',31)
    for j in range(3):
        yy=b+91+j*98
        txt(a+75,yy+36,f'{j+13}:00',23)
        box(a+137,yy,a+524,yy+74,'#e1e7eb',10)
        if j!=1:
            txt(a+330,yy+36,['進捗会議','','定例会議'][j],30)
    yy=b+189
    if scene=='invade':
        title='緊急会議'
        p=progress
        color=red
    else:
        title='資料作成' if scene in ('write','erase') else '仕事'
        p={'book':progress,'erase':max(0,min(1,1.75-q*2.5)),'write':progress}.get(scene,0)
        color=green
    if p>.04:
        box(a+137,yy,a+137+387*p,yy+74,color,8)
    if p>.65:
        txt(a+330,yy+36,title,34,paper)
    if p==0:
        txt(a+330,yy+36,'空き',29,'#607487')
    if scene in ('erase','invade','write'):
        xx=a+456+int(34*sin(u*4))
        d.polygon([(xx,yy+38),(xx+12,yy+89),(xx+22,yy+74),(xx+42,yy+74)],ink,paper,2)
