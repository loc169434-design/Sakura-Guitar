"""Select and orient real device captures. No device mockups or generated content."""
from pathlib import Path
import shutil,sys,subprocess
from PIL import Image
source=Path(sys.argv[1])
output=Path('StoreAssets')
devices={
    'phone':('Google-PlayStore','phone',['tune','learn','chordLibrary','playAlong','library','rhythm','studio']),
    'tablet7':('Google-PlayStore','tablet-7',['chordLibrary','library','tune','playAlong','learn']),
    'tablet10':('Google-PlayStore','tablet-10',['chordLibrary','learn','library','playAlong','tune']),
    'iphone':('Apple-AppStore','iPhone',['learn','chordLibrary','tune','library','playAlong','studio']),
    'ipad':('Apple-AppStore','iPad',['chordLibrary','library','learn','tune','playAlong','studio'])
}
for kind in (sys.argv[2:] or devices):
    store,device,screens=devices[kind]
    for locale in ('en','vi'):
        src=source/kind/locale
        dest=output/store/'Screenshots'/('en-US' if locale=='en' else 'vi')/device
        dest.mkdir(parents=True,exist_ok=True)
        for i,screen in enumerate(screens,1):
            file=src/(screen+'.png')
            target=dest/f'{i:02d}-{screen}.png'
            if screen=='playAlong' and kind=='phone':
                subprocess.run(['ffmpeg','-loglevel','error','-y','-ss','1.25','-i',str(src/'performance.mp4'),'-frames:v','1',str(target)],check=True)
            elif kind=='iphone' and screen!='learn':
                # simctl returns the physical display buffer even when content is landscape.
                with Image.open(file) as img:
                    assert img.height>img.width
                    img.transpose(Image.Transpose.ROTATE_90).convert('RGB').save(target)
            else:
                with Image.open(file) as img:
                    if 'A' in img.getbands():
                        assert img.getchannel('A').getextrema()==(255,255)
                        img.convert('RGB').save(target)
                    else:shutil.copyfile(file,target)
            with Image.open(target) as img:
                w,h=img.size
                assert img.mode=='RGB'
                if kind in ('phone','tablet7','tablet10'):
                    assert 320<=min(w,h) and max(w,h)<=3840 and max(w,h)<=min(w,h)*2
                else: assert sorted([w,h])==([1320,2868] if kind=='iphone' else [2064,2752])
                img.verify()
        print(locale,device,len(screens),flush=True)
