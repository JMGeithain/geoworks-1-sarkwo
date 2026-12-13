# Usage: python3 tests/render_info.py net.bin net.map info.png  (draws the info dialog)
import os; exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'emu.py')).read())
import sys
out=sys.argv[3]
mu.mem_write(0x3000*16+0xC4,(300).to_bytes(2,'little')); mu.mem_write(0x3000*16+0xC6,(262).to_bytes(2,'little'))
calls.clear(); call('info_paint')
img=Image.new('RGB',(300,262),'white'); d=ImageDraw.Draw(img)
area=0; text=0; font=10
for addr,r in calls:
    if addr==355: area=r['ax']&0xff
    elif addr==359: text=r['ax']&0xff
    elif addr==366: font=r['dx']
    elif addr==336: d.rectangle([r['ax'],r['bx'],r['cx']-1,r['dx']-1],fill=PAL[area])
    elif addr==330:
        base=r['ds']*16+r['si']; bs=bytearray()
        while True:
            c=mu.mem_read(base+len(bs),1)[0]
            if c==0: break
            bs.append(c)
        d.text((r['ax'],r['bx']),bs.decode('mac_roman'),fill=PAL[text])
    elif addr==326:
        base=r['ds']*16+r['si']; W,H=72,72; p=base+6
        for y in range(H):
            row=mu.mem_read(p,45); p+=45
            for x in range(W):
                if row[x>>3]&(0x80>>(x&7)):
                    b=row[9+(x>>1)]; c=(b>>4) if x%2==0 else b&15
                    img.putpixel((r['ax']+x,r['bx']+y),PAL[c])
img.save(out); print('ok', out)
