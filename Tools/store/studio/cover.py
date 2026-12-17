import film as f
from film import *
for l in ('vi','en'):
 f.lang=l
 atmosphere(0,1.3)
 instrument(2.36)
 icon(110,96,128)
 text('Sakura Guitar',54,264,125)
 linepair(3,106,370,phrase('Hợp âm','Your first'),phrase('đầu tiên','chord'),155,811)
 frame=Movie(base/'TrailerSources'/l/'wide_hand3d.mp4').at(.48)
 device(frame,(762,222,1122,776),1402,681,845,-6,30,16)
 flower(1814,938,119,1.6)
 cv2.imwrite('thumbnail-'+l+'-1280x720.png',cv2.resize(buf[:,:,:3],(1280,720),interpolation=cv2.INTER_AREA))

