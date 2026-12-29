"""icono_exe.py <plantilla.exe> <icono.png> <salida.exe>: cambia el icono sin mover nada de sitio."""
import sys,struct,io,lief
from PIL import Image
src,png,out=sys.argv[1:]; raw=bytearray(open(src,'rb').read()); pe=lief.PE.parse(src); im=Image.open(png).convert('RGBA')
base=512
def bmp(n):
    i=im.resize((n,n),Image.LANCZOS); px=i.tobytes('raw','BGRA'); row=n*4
    b=struct.pack('<IiiHHIIiiII',40,n,n*2,1,32,0,0,0,0,0,0)+b''.join(px[r*row:(r+1)*row] for r in range(n-1,-1,-1))
    return b+bytes((n+31)//32*4*n)
ic=[t for t in pe.resources.childs if t.id==3][0]; new={}
for c in ic.childs:
    d=c.childs[0]; old=bytes(d.content); n={1128:16,4264:32,9640:48,16936:64,67624:128}.get(len(old))
    if n: b=bmp(n); assert len(b)==len(old),(n,len(b),len(old))
    else:
        assert old[:4]==b'\x89PNG'
        for q in (256,160,96,64):
            f=io.BytesIO(); im.quantize(q,method=Image.Quantize.FASTOCTREE).save(f,'PNG',optimize=True); b=f.getvalue()
            if len(b)<=len(old): break
        assert len(b)<=len(old); b=b+bytes(len(old)-len(b))
    p=raw.find(old); assert p>0 and raw.find(old,p+1)<0; raw[p:p+len(old)]=b
open(out,'wb').write(raw); print('icono puesto',len(raw))
