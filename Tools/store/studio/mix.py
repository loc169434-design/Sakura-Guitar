import numpy as np,struct
from scipy.io import wavfile
from scipy import signal
from pathlib import Path
from cues import script
repo=Path(__file__).resolve().parents[3]
d=(repo/'android/app/src/main/assets/acoustic-guitar-bank.bin').read_bytes()
zones=struct.unpack_from('<H',d,6)[0]
bank=[struct.unpack_from('<4B5I3f',d,16+36*i) for i in range(zones)]
pcm=np.frombuffer(d[16+36*zones:],'<i2')/32768.
R=48000
music=np.zeros((R*48,2))
rng=np.random.default_rng(810)
def add(t,x,g,pan):
 a=round(t*R); y=music[a:a+len(x)]
 y+=x[:len(y),None]*np.array([1-pan,1+pan])*g
def pick(t,k,g=1,pan=0,damp=False,nylon=0):
 z=next(z for z in bank if z[0]==nylon and z[1]<=k<=z[2])
 rate,off,n=z[4:7]
 x=pcm[off:off+n]
 x=np.interp(np.arange(0,n-1,rate/R*2**((k-z[9])/12)),np.arange(n),x)
 x/=np.sqrt(np.mean(x[:9000]**2))
 u=np.arange(len(x))/R
 if damp:x=signal.sosfilt(signal.butter(2,1200,fs=R,output='sos'),x)*np.exp(-u*39)*1.35
 x*=np.minimum(1,(u[-1]-u)*8)
 add(t,x,.102*g,pan)
def brush(t,chord,g,pan=0,step=.021):
 for i,k in enumerate(chord):pick(t+i*step,k,g*rng.uniform(.75,1),pan+.045*(i-2))
G=[43,47,50,55,59,67];C=[48,52,55,60,64];Em=[40,47,52,55,59,64];D=[50,57,62,66];Am=[45,52,57,60,64]
for b,ch in enumerate([G,C,Em,D,C,G,Em,Em,Em,Em,C,G,Am,D,G,G]):
 t=b*3
 if b in (2,3,6,7,8,9,15):continue
 for j,ix in enumerate([0,-3,-2,-1,1,-2,-3,-2]):
  pick(t+j*.375+rng.uniform(.001,.017),ch[ix],[.89,.45,.58,.75,.7,.53,.48,.58][j],rng.uniform(-.36,.36),nylon=b%2)
 if b in [4,5,10,11,12,13,14]:
  brush(t+.012,ch,.28,-.38);brush(t+1.53,ch[::-1],.23,.38,.017)
  for j in range(8):
   u=np.arange(7200)/R
   if j in [0,4]:
    add(t+.375*j,np.sin(2*np.pi*(62*u+2*(1-np.exp(-u*36))))*np.exp(-u*23),.137,0)
   s=signal.sosfilt(signal.butter(2,7300,btype='highpass',fs=R,output='sos'),rng.normal(size=len(u)))
   add(t+.375*j,s*np.exp(-u*48)*np.minimum(u*900,1),.01 if j%2 else .018,.23)
   if j in [2,6]:add(t+.375*j,np.sin(2*np.pi*320*u)*np.exp(-u*63)+s*np.exp(-u*32)*.25,.06,-.25)
for t,k in [(6.06,40),(7.93,45),(9.76,50),(11.37,50)]: pick(t,k,.92)
for t,k in [(17.94,40),(18.14,47),(18.34,52),(20.0,47),(20.34,52),(23.68,52)]:pick(t,k,1.06,0,k==52)
for i,k in enumerate(Em):pick(25.875+.375*i,k,1.05,.09*(i-2.5))
brush(28.125,Em,.65,0,.025)
pick(29.26,67,.66,.26)
brush(45.06,G,.39,.26,.036)
pick(46.50,67,.88,-.18)
for i,n in enumerate([67,67,65,64,62,60,60,62]):
 pick(30+.75*i,n,1.05,.12)
 if i in (0,2,4,6):pick(30+i*.75,[48,48,43,48][i//2],.49,-.38,nylon=1)
pick(36,64,.71)
for c in [0,1]:
 t=np.arange(R*1.45)/R
 ir=rng.normal(size=t.size)*np.exp(-5.6*t)*(t>.024)
 ir=signal.sosfilt(signal.butter(2,5700,fs=R,output='sos'),ir)
 music[:,c]+=signal.fftconvolve(music[:,c],ir/np.linalg.norm(ir))[:len(music)]*.24
music[-R:]*=np.linspace(1,0,R)[:,None]**2
def save(name,x):wavfile.write(name+'.wav',R,np.int16(np.clip(x,-.999,.999)*32767))
save("guitar",music)
def stamp(t):
 m,s=divmod(round(t*1000),60000);s,ms=divmod(s,1000)
 return f'00:{m:02}:{s:02},{ms:03}'
for lang in ('en','vi'):
 sub=[];vo=np.zeros(len(music));duck=np.ones(len(vo));ts=np.arange(len(vo))/R;end=0
 for i,(t,txt,_) in enumerate(script[lang]):
  if i==11:txt="Sakura Guitar."
  fs,x=wavfile.read(('en' if i==11 else lang)+str(i)+'.wav')
  x=signal.resample_poly(x.astype(float),R,round(fs*(.935 if lang=='vi' and i!=11 else .985)))
  x=signal.sosfilt(signal.butter(2,91,fs=R,btype='highpass',output='sos'),x)
  x/=np.mean(x*x)**.5
  x=np.tanh(x*.31)
  x*=.145/np.sqrt(np.mean(x*x))
  x[:250]*=np.linspace(0,1,250);x[-310:]*=np.linspace(1,0,310)
  assert t-end>.22
  a=round(t*R); end=t+len(x)/R
  vo[a:a+len(x)]=x
  duck=np.minimum(duck,np.interp(ts,[t-.35,t+.02,end,end+.63],[1,.29,.29,1]))
  sub.append(f'{i+1}\n{stamp(t)} --> {stamp(max(t+1.38,end+.14))}\n{txt}\n')
 Path(lang+'.srt').write_text('\n'.join(sub))
 save(lang+'-voice',vo)
 mix=vo[:,None]+music*duck[:,None]*.91
 print(lang,mix.max(),mix.min(),end)
 save(lang+'-mix',np.tanh(mix*1.23)*.93)

