import resvg_py as svg,math,random
random.seed(0)
def out(name,w,h,s,n=2):
 Path(name+'.png').write_bytes(svg.svg_to_bytes(svg_string=f'<svg xmlns="http://www.w3.org/2000/svg" width="{w*n}" height="{h*n}" viewBox="0 0 {w} {h}">'+s+'</svg>'))
from pathlib import Path
def gradient(k,colors,x=1):
 return f'<linearGradient id="{k}" x2="{x}" y2="1">'+''.join(f'<stop offset="{i/(len(colors)-1)}" stop-color="#{c}"/>' for i,c in enumerate(colors))+'</linearGradient>'
def blossom(x,y,r,a):
 return f'<g transform="translate({x},{y}) scale({r/50}) rotate({a})">'+''.join(f'<path d="M0 0 Q-34 -30 -7 -50 L0 -43 L7 -50 Q34 -30 0 0" fill="url(#pink)" transform="rotate({i*72})"/>' for i in range(5))+''.join(f'<circle cx="0" cy="13" r="2" fill="#fff1bf" transform="rotate({i*36})"/>' for i in range(10))+'<circle r="6" fill="#ffd898"/></g>'
defs=gradient('pink',['fff7f6','ffbcdb','f25c99'],0)
out('flower',110,110,'<defs>'+defs+'</defs>'+blossom(55,55,50,12))
out('petal',62,80,'<defs>'+defs+'</defs><path d="M12 77 Q-15 16 38 3 L37 14 L50 5 Q72 44 12 77" fill="url(#pink)"/>')
outline='M450 450 C220 449 138 566 202 738 C260 898 35 916 49 1158 C59 1365 250 1424 450 1424 C650 1424 841 1365 851 1158 C865 916 640 898 698 738 C762 566 680 449 450 450Z'
s='<defs>'+defs+gradient('body',['86f5ff','43b8fd','3463f3','3235b6','131457'])+gradient('rim',['ffffff','92f5ff','2a51b6','8fc5ff'])+gradient('wood',['252360','0c1746','202056','0d173f'])+gradient('gold',['fffaed','f5b382','fff6af','f6b679'])+f'<clipPath id="top"><path d="{outline}"/></clipPath></defs>'
for off,color,sw,stroke in [(25,'#081337',8,'#557bc9'),(14,'#12388b',9,'#408fff'),(0,'url(#body)',13,'url(#rim)')]:
 s+=f'<path d="{outline}" transform="translate(0 {off})" fill="{color}" stroke="{stroke}" stroke-width="{sw}"/>'
s+='<g clip-path="url(#top)">'
for x in range(10,900,4):
 s+=f'<path d="M{x} 450q{random.randrange(-15,15)} 410 0 980" fill="none" stroke="white" stroke-opacity="{random.random()*.065}" stroke-width="{random.random()*2}"/>'
for i in range(35):
 s+=f'<path d="M-40 {950+i*11} C300 {1300+i*7} 560 {760+i*22} 960 {870+i*10}" fill="none" stroke="#a9dcff" stroke-opacity=".34" stroke-width="1.5"/>'
s+='<path d="M792 1310 Q683 1286 626 1150 Q690 1244 807 1260Z M714 1250Q735 1206 723 1180Q750 1225 724 1261 M692 1232 Q639 1228 622 1206 Q654 1222 684 1216" fill="#172567"/>'
for x,y,r in [(711,1175,52),(626,1142,33),(585,1200,48),(678,1283,32),(509,1282,16),(625,1083,17),(258,664,41),(234,736,25),(302,614,21)]:
 s+=blossom(x,y,r,x)
s+='</g>'
for r,color,stroke in [(232,'none',2),(225,'#143699',6),(210,'none',3),(198,'#071233',7),(187,'#060925',2)]:
 s+=f'<circle cx="450" cy="827" r="{r}" fill="{color}" stroke="url(#gold)" stroke-width="{stroke}"/>'
for i in range(88):
 s+=f'<path d="M450 606l3 5 -3 4 -3 -4Z" transform="rotate({i*360/88} 450 827)" fill="#a4eeff"/>'
s+='<path d="M388 -5H512L542 679H358Z" fill="url(#wood)" stroke="url(#rim)" stroke-width="7"/>'
for i in range(13):
 y=708-800*(1.05946**i-1)
 w=60+y*.045
 if y<0 or y>660: continue
 s+=f'<path d="M{450-w} {y}h{2*w}" stroke="#99add6" stroke-width="5"/><path d="M{450-w} {y-2}h{2*w}" stroke="#f7edda" stroke-width="2"/>'
 if i%2==0:s+=f'<circle cx="450" cy="{y-26}" r="6" fill="#accfee"/>'
s+='<path d="M267 1090 Q450 1122 633 1090 L614 1170 Q450 1244 286 1170Z" fill="url(#wood)" stroke="#769cf3" stroke-width="5"/><rect x="321" y="1120" width="258" height="12" rx="6" fill="#ffecda"/>'
for i in range(6):
 x=450+(i-2.5)*39
 s+=f'<path d="M{450+(i-2.5)*20} -6 L{x} 1160" stroke="#041331" opacity=".55" stroke-width="{6-i*.6}" transform="translate(2,3)"/><path d="M{450+(i-2.5)*20} -6 L{x} 1160" stroke="url(#gold)" stroke-width="{5.5-i*.6}"/><circle cx="{x}" cy="1160" r="11" fill="#09102a" stroke="#d9efff" stroke-width="2"/>'
out('instrument',900,1460,s)

