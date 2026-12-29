"""Draws the Knight Buddy knight and makes every logo and app icon from it.

All shapes are our own. Run from the project folder (needs Firefox and
ImageMagick):  python3 tool/brand/knight.py [yellow|blue|cream|red]
"""
import json, math, os, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

INK='#17130F'; G='#55B43C'; D='#2F8A2A'; L='#A5E07E'
HEAD=("M186 26 L222 78 C318 84 376 168 372 288 C371 334 360 366 352 398 L104 398 "
      "C106 344 142 312 176 280 C190 266 194 250 188 236 C166 250 146 250 128 262 "
      "C112 288 78 294 56 274 C34 254 36 226 52 208 C78 182 88 160 100 134 C112 106 134 88 160 78 Z")
def knight():
    dots=''.join(f'<circle cx="{x+(6.5 if (y//13)%2 else 0)}" cy="{y}" r="{1.2+3.6*max(0,min(1,(x-150)/220))}"/>' for y in range(80,520,13) for x in range(150,420,13))
    return f'''
<defs><clipPath id="h"><path d="{HEAD}"/></clipPath>
<clipPath id="b"><path d="M92 396 H364 Q376 396 376 408 V424 Q376 436 364 436 H92 Q80 436 80 424 V408 Q80 396 92 396Z M104 436 H352 L374 476 H82Z M66 474 H390 Q404 474 404 488 V512 Q404 526 390 526 H66 Q52 526 52 512 V488 Q52 474 66 474Z"/></clipPath></defs>
<g stroke="{INK}" stroke-width="15" stroke-linejoin="round" stroke-linecap="round">
<path d="M104 434 H352 L374 478 H82Z" fill="{D}"/>
<rect x="52" y="474" width="352" height="52" rx="14" fill="{G}"/>
<rect x="80" y="394" width="296" height="42" rx="13" fill="{G}"/>
<path d="{HEAD}" fill="{G}"/></g>
<g clip-path="url(#h)">
<path d="M222 78 C318 84 376 168 372 288 C371 334 360 366 352 398 L300 398 C322 330 318 300 296 284 C314 276 318 262 312 244 C296 246 288 240 284 226 C300 216 302 202 292 184 C276 190 266 182 262 168 C274 156 270 138 256 124 C240 128 228 118 222 78Z" fill="{D}"/>
<path d="M104 398 C108 344 142 314 178 280 C190 268 194 252 190 236 C214 226 236 214 246 192 C250 262 170 300 160 398Z" fill="{D}"/>
<g fill="{INK}" opacity=".16">{dots}</g>
<path d="M112 146 C122 116 146 100 170 96" fill="none" stroke="{L}" stroke-width="11" stroke-linecap="round"/>
<path d="M62 232 C70 222 78 212 84 202" fill="none" stroke="{L}" stroke-width="10" stroke-linecap="round"/>
<path d="M222 380 C226 330 262 300 268 246" fill="none" stroke="{L}" stroke-width="11" stroke-linecap="round"/></g>
<g clip-path="url(#b)"><path d="M300 380 H420 V540 H330Z" fill="{D}"/><path d="M72 490 H220 M98 410 H200" stroke="{L}" stroke-width="9" stroke-linecap="round"/></g>
<g fill="none" stroke="{INK}" stroke-linecap="round" stroke-linejoin="round">
<path d="{HEAD}" stroke-width="15"/>
<rect x="52" y="474" width="352" height="52" rx="14" stroke-width="15"/><rect x="80" y="394" width="296" height="42" rx="13" stroke-width="15"/>
<path d="M222 78 C228 118 240 128 256 124 C270 138 274 156 262 168 C266 182 276 190 292 184 C302 202 300 216 284 226 C288 240 296 246 312 244 C318 262 314 276 296 284" stroke-width="9"/>
<path d="M188 236 C212 228 232 214 240 192" stroke-width="10"/>
<path d="M62 262 C82 262 98 252 108 240" stroke-width="8"/>
<path d="M188 52 C188 66 192 76 200 86" stroke-width="8"/></g>
<ellipse cx="66" cy="228" rx="8" ry="6.5" fill="{INK}" transform="rotate(-40 66 228)"/>
<ellipse cx="160" cy="155" rx="15" ry="19" fill="{INK}" transform="rotate(18 160 155)"/><circle cx="155" cy="147" r="5.5" fill="#fff"/>
<path d="M132 138 C147 120 171 118 188 133" fill="none" stroke="{INK}" stroke-width="10" stroke-linecap="round"/>'''
def rays(a,b,n=16):
    s=f'<rect width="1024" height="1024" fill="{a}"/><g fill="{b}">'
    for i in range(n):
        t=2*math.pi*i/n; u=t+math.pi/n
        s+=f'<path d="M512 560 L{512+1300*math.cos(t):.0f} {560+1300*math.sin(t):.0f} L{512+1300*math.cos(u):.0f} {560+1300*math.sin(u):.0f}Z"/>'
    return s+'</g>'
def dots(a,b):
    s=f'<rect width="1024" height="1024" fill="{a}"/><g fill="{b}">'
    for j,y in enumerate(range(0,1060,48)):
        for x in range(0,1060,48): s+=f'<circle cx="{x+(24 if j%2 else 0)}" cy="{y}" r="{3+17*((x+y)/2048)**1.6:.1f}"/>'
    return s+'</g>'
BG={'yellow':rays('#FFD23F','#FFE27A'),'blue':rays('#7FD1FF','#B5E5FF'),'cream':dots('#FFF3D1','#FFD97A'),'red':rays('#D92F4B','#E9526A')}

SHAPE=f"{HEAD} M80 394 H376 V436 H354 L374 474 H404 V526 H52 V474 H82 L104 436 H80Z"

def scene(bg='', height=0.62, shadow=True):
    """A 1024 square with the knight in the middle, [height] of it tall."""
    k=1024*height/520; x=512-(228+(8 if shadow else 0))*k; y=512-(272+(8 if shadow else 0))*k
    sh=f'<g transform="translate({x+16*k} {y+16*k}) scale({k})"><path d="{SHAPE}" fill="{INK}" stroke="{INK}" stroke-width="15" stroke-linejoin="round"/></g>' if shadow else ''
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{bg}{sh}<g transform="translate({x} {y}) scale({k})">{knight()}</g></svg>'

def plain(back):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="784" height="1064" viewBox="32 6 392 532"><rect x="0" y="0" width="500" height="600" fill="{back}"/>{knight()}</svg>'

def im(*a): subprocess.run(['convert',*map(str,a)],check=True)

def main():
    bg=BG[sys.argv[1] if len(sys.argv)>1 else 'yellow']
    t=tempfile.mkdtemp(prefix='kb-brand-')
    fill=lambda c:f'<rect width="1024" height="1024" fill="{c}"/>'
    jobs={'bg':(f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">{bg}</svg>',1024,1024),
          'full':(scene(bg,0.70),1024,1024),
          'fg_ink':(scene(fill(INK),0.49),1024,1024),'fg_white':(scene(fill('#fff'),0.49),1024,1024),
          'k_ink':(plain(INK),784,1064),'k_white':(plain('#fff'),784,1064)}
    def draw(j):
        n,(svg,w,h)=j; f=f'{t}/{n}'; open(f+'.svg','w').write(svg); os.mkdir(f+'.profile')
        subprocess.run(['firefox','--headless','--no-remote','--profile',f+'.profile',f'--window-size={w},{h}','--screenshot',f+'.png',f'file://{f}.svg'],check=True,timeout=40,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    with ThreadPoolExecutor(3) as ex: list(ex.map(draw,jobs.items()))
    # See-through edges: everything outside is ink where it meets the outline.
    for n in ('fg','k'):
        im(f'{t}/{n}_white.png',f'{t}/{n}_ink.png','-compose','difference','-composite','-channel','R','-separate','+channel','-level','0,90.98%','-negate',f'{t}/{n}_a.png')
        im(f'{t}/{n}_ink.png',f'{t}/{n}_a.png','-alpha','off','-compose','CopyOpacity','-composite',f'{t}/{n}.png')
    im(f'{t}/fg_ink.png','-channel','G','-separate','+channel','-level','25%,45%',f'{t}/mono_a.png')
    im('-size','1024x1024','xc:white',f'{t}/mono_a.png','-alpha','off','-compose','CopyOpacity','-composite',f'{t}/mono.png')
    out=['-colorspace','sRGB','-depth','8','-strip']
    im(f'{t}/k.png','-resize','x600',*out,'PNG32:assets/brand/knight.png')
    res='android/app/src/main/res'
    for d,s in {'mdpi':1,'hdpi':1.5,'xhdpi':2,'xxhdpi':3,'xxxhdpi':4}.items():
        m=f'{res}/mipmap-{d}'; b=int(108*s); q=int(48*s)
        im(f'{t}/fg.png','-resize',f'{b}x{b}',*out,f'PNG32:{m}/ic_launcher_foreground.png')
        im(f'{t}/mono.png','-resize',f'{b}x{b}',*out,f'PNG32:{m}/ic_launcher_monochrome.png')
        im(f'{t}/bg.png','-alpha','off','-resize',f'{b}x{b}',*out,f'PNG24:{m}/ic_launcher_background.png')
        for name,r in (('ic_launcher',210),('ic_launcher_round',512)):
            im(f'{t}/full.png','(','-size','1024x1024','xc:black','-fill','white','-draw',f'roundrectangle 0,0 1023,1023 {r},{r}',')','-alpha','off','-compose','CopyOpacity','-composite','-resize',f'{q}x{q}',*out,f'PNG32:{m}/{name}.png')
        im(f'{t}/k.png','-resize',f'x{int(120*s)}',*out,f'PNG32:{res}/drawable-{d}/launch_knight.png')
    ios='ios/Runner/Assets.xcassets/AppIcon.appiconset'
    for i in json.load(open(f'{ios}/Contents.json'))['images']:
        px=round(float(i['size'].split('x')[0])*float(i['scale'][0]))
        im(f'{t}/full.png','-alpha','off','-resize',f'{px}x{px}',*out,f"PNG24:{ios}/{i['filename']}")
    shutil.rmtree(t)

if __name__=='__main__': main()
