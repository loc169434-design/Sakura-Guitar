import skia as sk, numpy as np,cv2,math,random,subprocess,sys,time
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
from functools import lru_cache
from math import sin,cos,pi,exp
base=Path(__file__).resolve().parents[3]/'StoreAssets/Master'
W,H=1920,1080
cv2.setNumThreads(1)
buf=np.empty((H,W,4),np.uint8)
surf=sk.Surface(buf,colorType=sk.ColorType.kBGRA_8888_ColorType)
c=surf.getCanvas()
rect=sk.Rect.MakeXYWH
sample=sk.SamplingOptions(sk.FilterMode.kLinear)
def limit(a):return min(1,max(0,a))
def ease(x):
 x=limit(x);return x*x*(3-2*x)
def enter(x):return 1-(1-limit(x))**4
def paint(color,alpha=1,stroke=0):
 p=sk.Paint(AntiAlias=True,Color=0xff000000+int(color,16));p.setAlphaf(limit(alpha))
 if stroke:p.setStyle(sk.Paint.kStroke_Style);p.setStrokeWidth(stroke)
 return p
def rounded(x,y,w,h,r,col,alpha=1,stroke=0):
 c.drawRoundRect(rect(x,y,w,h),r,r,paint(col,alpha,stroke))
def disk(x,y,r,col,a=1,s=0):c.drawCircle(x,y,r,paint(col,a,s))
@lru_cache(None)
def load(path):return sk.Image.open(str(path)).makeRasterImage()
def show(img,x,y,w=None,h=None,a=1,src=None):
 if a<.001:return
 if w is None:w=img.width()
 if h is None:h=w*img.height()/img.width()
 p=sk.Paint(AntiAlias=True,Alphaf=limit(a))
 if src:c.drawImageRect(img,rect(*src),rect(x,y,w,h),sample,p)
 else:c.drawImageRect(img,rect(x,y,w,h),sample,p)
@lru_cache(None)
def words(txt,size,font,color):
 f=ImageFont.truetype(font+'.ttf',size*2)
 if font=='italic':f.set_variation_by_axes([560])
 l,t,r,b=f.getbbox(txt);im=Image.new('RGBA',(r-l+20,b-t+20))
 ImageDraw.Draw(im).text((10-l,10-t),txt,font=f,fill='#'+color)
 return sk.Image.fromarray(np.array(im),colorType=sk.ColorType.kRGBA_8888_ColorType)
def text(txt,size,x,y,col='ffffff',font='bold',a=1,center=False,mw=1800):
 im=words(txt,size,font,col);w=min(im.width()*.5,mw)
 show(im,x-w*.5 if center else x,y,w,a=a)
def phrase(vi,en):return vi if lang=='vi' else en
def gradient(ix):
 y,x=np.mgrid[0:1080,0:1920].astype('float32')
 u=[.73,.7,.7,.29,.52,.56,.77,.75][ix]
 b=np.full((1080,1920,3),[6,10,39],dtype=np.float32)
 for xx,yy,rad,clr in [(u,.47,690,[13,58,148]),(u,.55,490,[8,41,88]),(.28,-.15,870,[18,28,78]),(1-u,1.16,620,[56,24,87]),(u+.19,1.05,530,[71,23,45])]:
  b+=np.exp(-((x-W*xx)**2+(y-H*yy)**2)/rad**2)[:,:,None]*clr
 b+=np.random.default_rng(11).normal(0,1.45,(1080,1920,1))
 return sk.Image.fromarray(cv2.cvtColor(b.clip(0,255).astype(np.uint8),cv2.COLOR_RGB2RGBA),colorType=sk.ColorType.kRGBA_8888_ColorType)
grad=lru_cache(2)(gradient)
rng=random.Random(176)
stars=[(rng.random()*W,rng.random()*H,rng.random()*2+1,rng.random()*8) for _ in range(135)]
petals=[(rng.random()*W,rng.random()*1450,rng.random()*32+12,rng.random()*8) for _ in range(24)]
def atmosphere(s,t):
 c.drawImage(grad(s),0,0)
 for x,y,r,b in stars:
  m=.5+.5*cos(t*1.8+b)
  yy=(y-t*(r+4))%H
  disk(x,yy,r,'daebff',.13+.47*m)
  if r>2.8:
   rounded(x-1,yy-9,2,18,1,'d5faff',m*.65);rounded(x-7,yy-1,14,2,1,'d5faff',m*.65)
 for j in range(6):
  p=sk.Path();p.moveTo(-10,795+33*j+sin(t)*22)
  p.cubicTo(500,1100+20*j,1100,1110+33*j+60*cos(t*.72),1960,390+52*j+105*sin(t*.7))
  c.drawPath(p,paint('80caff',.20,1.65))
 for i,(x,y,r,b) in enumerate(petals):
  xx=(x-44*t+35*sin(t+b))%2100-110;yy=(y+t*(24+r*1.5))%1330-130
  if 240<yy<820 and (xx<900 if s!=3 else xx>1080):continue
  c.save();c.translate(xx,yy);c.rotate(50*sin(t+b)+t*25);c.scale(.7+.26*sin(b+t*2),1)
  show(load('petal.png'),-r/2,-r*.6,r,a=.42+.43*sin(b)**2);c.restore()
def flower(x,y,w,t):
 c.save();c.translate(x,y+14*sin(t));c.rotate(t*10);show(load('flower.png'),-w/2,-w/2,w);c.restore()
def icon(x,y,w):
 c.save();c.clipRRect(sk.RRect.MakeRectXY(rect(x,y,w,w),w*.245,w*.245),True);show(load(base/'SakuraGuitar-Icon-1024x1024.png'),x,y,w);c.restore()
def logo():
 icon(100,76,78);text('Sakura Guitar',37,194,92)
def linepair(u,x,y,top,bottom,sz=104,mw=808):
 for i,(txt,face,col) in enumerate([(top,'bold','ffffff'),(bottom,'italic','ffbfd6')]):
  a=enter((u-.17-.29*i)/.94)
  text(txt,sz+10*i,x-3,y+i*(sz*1.18)+68*(1-a),col,face,a,mw=mw)
def head(tag,x,y,u):
 q=enter((u-.02)/.58)
 rounded(x,y+12,60*q,5,2,'ffb4cb',q)
 text(tag.upper(),25,x+76,y-4,'acdfff','bold',q)
def instrument(u,end=False):
 z=enter(u/2.4) if not end else enter(u/1.3)
 c.save()
 c.translate(1397+(1-z)*(-390 if not end else 660)+16*sin(u*.8),577+(1-z)*(-50 if not end else 120)+12*cos(u))
 c.rotate(24+1.8*sin(.66*u)+(1-z)*(-29 if not end else 14))
 sc=(1.28 if not end else 1.22)+(1-z)*(.92 if not end else .28)-.018*u
 c.scale(sc,sc)
 show(load('instrument.png'),-450,-827,900)
 for i in range(6):
  d=(u-.375*i)%3
  if d<1.11:
   x=(i-2.5)*33.55
   p=sk.Path();p.moveTo(x-2*(i-2.5),-142)
   p.quadTo(x+sin(d*63)*13*exp(-d*3),70,(i-2.5)*38.5,295)
   c.drawPath(p,paint('ffefb1',.81*exp(-d*3),2.6))
   disk(x,0,13+145*d,'ffe8ae',.64*(1-d)**3,2.8)
 c.restore()
 flower(1820,210,116,u);flower(914,850,88,u+2)
def device(im,src,x,y,w,tilt=0,r=35,edge=15):
 h=w*src[3]/src[2]
 c.save();c.translate(x,y);c.rotate(tilt);c.translate(-w/2,-h/2)
 for d in (52,34,24):
  rounded(-d,26-d,w+2*d,h+2*d,r+d,'000927',.085)
 rounded(-edge-3,-edge-3,w+2*edge+6,h+2*edge+6,r+edge+3,'9dbaf3')
 rounded(-edge,-edge,w+edge*2,h+edge*2,r+edge,'070c1e')
 c.clipRRect(sk.RRect.MakeRectXY(rect(0,0,w,h),r,r),True)
 show(im,0,0,w,h,src=src);c.restore()
class Movie:
 def __init__(self,path):
  self.fp=cv2.VideoCapture(str(path));self.frame=None;self.next=0
 def at(self,t):
  while self.next<=t:
   ok,x=self.fp.read()
   if not ok:self.next=100;break
   self.frame=sk.Image.fromarray(cv2.cvtColor(x,cv2.COLOR_BGR2BGRA),colorType=sk.ColorType.kBGRA_8888_ColorType)
   self.next=self.fp.get(cv2.CAP_PROP_POS_MSEC)/1000
  return self.frame
@lru_cache(3)
def movie(key):return Movie(base/'TrailerSources'/lang/(key+'.mp4'))
def phone(pat):
 return load(next((base/'RawCaptures/android'/phrase('vi','en-US')/'phone').glob(pat+'*.png')))
def notes(u,x,y):
 for i,name in enumerate('EADGBE'):
  f=enter((u-.72-i*.083)/.44)
  j=[0,1.94,3.96,7,8,9][i]
  a=ease((u-j)*4)*(1-ease((u-j-1.88)*3))
  disk(x+92*i,y,32*f,'ffffff',.14*f)
  disk(x+92*i,y,33*f,'6af4c9',a)
  text(name,30,x+92*i,y-17,'0a2250' if a>.6 else 'ffffff','bold',f,True)

def chord(u):
 # Six lines are the guitar strings, from low E to high E.
 x0=666;y0=227;gap=116
 for i,n in enumerate('EBEGBE'):
  x=x0+gap*i;y=y0
  a=enter((u-.08-i*.055)/.58)
  when=1.875+i*.375
  dt=u-when if u<4.125 else u-4.125-i*.025
  pulse=exp(-max(0,dt)*3.7) if dt>=0 else 0
  for j in [21,11]:
   rounded(x-j/2,y0,j,560,5,'89f8ff',pulse*.25)
  p=sk.Path();p.moveTo(x,y0);p.quadTo(x+pulse*29*sin(dt*64),y0+285,x,y0+560*a)
  c.drawPath(p,paint('ffffff' if dt>=0 else '89abe9',a,6.3-i*.65))
  if i not in (1,2):disk(x,179,15,'ffffff',a,3.6)
  else:
   disk(x,437,42,'50e6b7' if i==1 else 'ffd566',a)
   text(str(i+1),40,x,415,'142249','bold',a,True)
  if dt>=0:
   disk(x,853,43+24*pulse,'7eefff',pulse*.27)
   disk(x,853,37,'8af4fe',.85)
   text(n,34,x,834,'0a1c41','bold',1,True)
  if pulse>.01:disk(x,622,10+85*(1-pulse),'cfffee',pulse,4)
 for j in range(4):
  y=y0+j*140
  rounded(x0-8,y,596,13 if j==0 else 4,2,'ffffff',.78 if j==0 else .55)
 rounded(x0-8,787,596,4,2,'ffffff',.52)
def halo(cx,cy,t):
 for j in range(3):
  a=(j/3+t*.49)%1
  disk(cx,cy,355+485*a,'9fcaff',.36*(1-a),2.5)
def screen(s,u):
 t=s*6+u
 atmosphere(s,t)
 q=enter(u/.95)
 if s==0:
  instrument(u)
  linepair(u,112,373,phrase('Bạn muốn chơi','What’s your'),phrase('bài nào?','first song?'),103,790)
  if u>.34:logo()
 elif s==1:
  logo();halo(1370,524,u)
  head(phrase('Lên dây','Tuner'),112,296,u)
  linepair(u,110,385,phrase('Từng dây','One string'),phrase('một thôi.','at a time.'),106)
  notes(u,155,735)
  z=ease((u-2.85)/1.46)
  frame=movie('phone_tuner').at((u+.025)*(1 if lang=='vi' else 1.061))
  device(frame,(0,0,1080,1920),1350+640*(1-q)-52*z,546+17*cos(u)+174*z,486+13*u+240*z,5*(1-z)+12*(1-q),54,17)
 elif s==2:
  logo()
  head(phrase('Hợp âm 3D','3D chords'),105,311,u)
  linepair(u,102,405,phrase('Đặt tay','Where do my'),phrase('ở đâu?','fingers go?'),89,580)
  z=ease((u-1.88)/1.44)
  frame=movie('wide_hand3d').at(.12+u*(1.08 if lang=='vi' else .96))
  device(frame,(756,220+220*z,1132,784-314*z),1272+642*(1-q),552+13*cos(1.3*u),1012+54*z+u*5,-3+3*z,32)
  flower(1775,881,82,u+2)
 elif s==3:
  a=ease((u-2.2)/.74)
  frame=movie('wide_aitutor').at(.035+u*(.97 if lang=='vi' else .795))
  device(frame,(30,326,1136,596),639-728*(1-q),548,1045+u*9,2.5*(1-a),34)
  head(phrase('Gia sư nghe đàn','Live feedback'),1251,318,u)
  if a<.52:
   c.save();c.translate(0,-90*a);linepair(min(u,(.52-a)*2),1245,400,phrase('Dây số 4','String four'),phrase('bị tịt.','is muted.'),86,579);c.restore()
  else:linepair((u-2.58)*1.8,1245,400,phrase('Cong nhẹ','Curl your'),phrase('đầu ngón.','fingertip.'),86,579)
  for i in range(6):
   x=1283+i*86;active=i==2
   disk(x,720,32,'ff86ac' if active else 'ffffff',1 if active else .15)
   if active:disk(x,720,34+16*(u%1),'ff9dc8',1-u%1,3)
   text(str(6-i),29,x,702,'281139' if active else 'ffffff','bold',1,True)
  logo()
 elif s==4:
  halo(958,486,u);chord(u)
  a=enter((u-.28)/.9)
  text('Em',157,348,375+56*(1-a),'ffffff','bold',a,True)
  text(phrase('Mi thứ','E minor'),64,350,558+56*(1-a),'ffb8d5','italic',a,True)
  text(phrase('Nghe thử','Listen'),62,1550,439,'ffffff','bold',q,True)
  text(phrase('nhé.','closely.'),69,1550,519,'ffbddb','italic',q,True)
  for i in range(27):
   v=max(0,u-1.875)
   h=4+(18+33*sin(i*.54+v*5)**2)*sin(pi*i/27)*(.08+(.9 if u>1.875 else .04)*exp(-((v%.375)*3)))
   rounded(1408+11*i,675-h,5,2*h,2.5,'94e0ff',q)
  flower(1532,242,102,t);flower(456,772,73,t)
 elif s==5:
  text(phrase('Tập theo từng nốt','Play it note by note'),78,960,68+40*(1-q),'ffffff','bold',q,True)
  frame=movie('performance').at(.03+u*(.919 if lang=='vi' else .831))
  device(frame,(76,76,1187,600),960,628+230*(1-q),1366+22*u,0,29,14)
 elif s==6:
  logo()
  head(phrase('Thư viện','Song library'),108,305,u)
  linepair(u,105,400,phrase('Đến lượt','Make it'),phrase('bạn chơi.','your own.'),103,682)
  for pat,x,axis,dt in [('02_',1490,8,.0),('08_',1100,-6,.22)]:
   a=enter((u-dt)/1.06)
   im=phone(pat)
   device(im,(0,0,im.width(),im.height()),x+(1-a)*640+24*sin(u*.69+dt*13),544+16*cos(u+dt*10)+340*(1-a),367+u*4,axis+15*(1-a),44,13)
  flower(1660,895,116,u)
 elif s==7:
  instrument(u,True)
  icon(113,215+50*(1-q),182)
  text('Sakura Guitar',110,105,445+76*(1-q),'ffffff','bold',q,mw=815)
  a=enter((u-.61)/.94)
  text(phrase('Chơi bài bạn yêu.','Play the song you love.'),68,107,591+35*(1-a),'ffc1d9','italic',a,mw=737)
  a=enter((u-1.6)/.9)
  if a>0:
   rounded(114,757+42*(1-a),611,108,54,'ffffff',a)
   text(phrase('Tải miễn phí trên Google Play','Get it free on Google Play'),37,419,785+42*(1-a),'112456','bold',a,True,545)
def draw(i):
 global previous
 s=i//360;u=(i%360)/60
 screen(s,u)
 if s and u<.49 and 'previous' in globals():
  m=ease(u/.49)
  x=-430+2700*m
  c.save()
  clip=sk.Path();clip.moveTo(x+360,0);clip.lineTo(x-40,1080);clip.lineTo(2540,1080);clip.lineTo(2540,0);clip.close()
  c.clipPath(clip,True);c.drawImage(previous,0,0);c.restore()
  for j,col in enumerate(['ffb6d4','8ee6ff','486cf2']):
   w=(33 if s in (1,4,7) else 11)*sin(m*pi)
   c.drawLine(x+360+w*(j-1),0,x-40+w*(j-1),1080,paint(col,1,w+1))
 if i%360==359:previous=surf.makeImageSnapshot()
def stills():
 imgs=[]
 for i in [0,1.2,4.7,7.85,10.65,13.42,16.31,19.54,21.9,24.96,28.51,33.6,39.6,46.4]:
  draw(round(i*60));imgs.append(cv2.resize(buf[:,:,:3],(560,315),interpolation=cv2.INTER_AREA))
 cv2.imwrite('proof-'+lang+'.jpg',np.vstack([np.hstack(imgs[i:i+2]) for i in range(0,len(imgs),2)]),[1,94])
if __name__=='__main__':
 lang=sys.argv[1]
 if len(sys.argv)==2:stills()

 else:
  begin=time.time()
  args=['ffmpeg','-y','-loglevel','error','-f','rawvideo','-video_size','1920x1080','-pix_fmt','bgra','-r','60','-i','-','-i',lang+'-mix.wav','-vf','scale=out_color_matrix=bt709:out_range=tv:flags=bicubic,format=yuv420p','-color_primaries','bt709','-colorspace','bt709','-color_trc','bt709','-c:v','libx264','-threads','4','-preset','veryfast','-crf','16','-g','120','-c:a','aac','-b:a','256k','-ar','48000','-movflags','+faststart','Sakura-Guitar-'+lang+'.mp4']
  proc=subprocess.Popen(args,stdin=subprocess.PIPE)
  for i in range(48*60):
   draw(i)
   proc.stdin.write(buf.data)
   if i%180==0:print(lang,i,round(time.time()-begin,2),flush=True)
  proc.stdin.close()
  if proc.wait():raise RuntimeError('ffmpeg')

