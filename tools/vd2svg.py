"""Convert Android VectorDrawable XML files to SVG imagesets for an Xcode asset catalog."""
import sys, os, json, xml.etree.ElementTree as ET
A='{http://schemas.android.com/apk/res/android}'
def color(c):
    if not c: return None, 1.0
    if c.startswith('@'): return '#000000', 1.0
    c=c.lstrip('#')
    if len(c)==8: a=int(c[:2],16)/255; return '#'+c[2:], a
    if len(c)==6: return '#'+c, 1.0
    if len(c)==4: a=int(c[0]*2,16)/255; return '#'+''.join(ch*2 for ch in c[1:]), a
    if len(c)==3: return '#'+''.join(ch*2 for ch in c), 1.0
    return '#000000',1.0
def dim(v): return float(v.replace('dp','').replace('dip',''))
def conv(el, out, gradients):
    tag=el.tag
    if tag=='group':
        t=[]
        tx=float(el.get(A+'translateX','0')); ty=float(el.get(A+'translateY','0'))
        px=float(el.get(A+'pivotX','0')); py=float(el.get(A+'pivotY','0'))
        sx=float(el.get(A+'scaleX','1')); sy=float(el.get(A+'scaleY','1')); r=float(el.get(A+'rotation','0'))
        if tx or ty: t.append(f'translate({tx},{ty})')
        if px or py: t.append(f'translate({px},{py})')
        if r: t.append(f'rotate({r})')
        if sx!=1 or sy!=1: t.append(f'scale({sx},{sy})')
        if px or py: t.append(f'translate({-px},{-py})')
        out.append(f'<g transform="{" ".join(t)}">' if t else '<g>')
        for ch in el: conv(ch,out,gradients)
        out.append('</g>')
    elif tag=='path':
        d=el.get(A+'pathData','')
        attrs=[f'd="{d}"']
        fill=el.get(A+'fillColor')
        # gradient fill via aapt:attr
        for aa in el:
            if aa.tag.endswith('attr') and aa.get('name','').endswith('fillColor'):
                g=aa[0]; gid=f'g{len(gradients)}'
                typ=g.get(A+'type','linear')
                stops=''.join(f'<stop offset="{it.get(A+"offset")}" stop-color="{color(it.get(A+"color"))[0]}" stop-opacity="{color(it.get(A+"color"))[1]:.3f}"/>' for it in g if it.tag=='item')
                if not stops:
                    sc,so=color(g.get(A+'startColor')); ec,eo=color(g.get(A+'endColor'))
                    stops=f'<stop offset="0" stop-color="{sc}" stop-opacity="{so:.3f}"/><stop offset="1" stop-color="{ec}" stop-opacity="{eo:.3f}"/>'
                if typ=='radial':
                    gradients.append(f'<radialGradient id="{gid}" gradientUnits="userSpaceOnUse" cx="{g.get(A+"centerX")}" cy="{g.get(A+"centerY")}" r="{g.get(A+"gradientRadius")}">{stops}</radialGradient>')
                else:
                    gradients.append(f'<linearGradient id="{gid}" gradientUnits="userSpaceOnUse" x1="{g.get(A+"startX")}" y1="{g.get(A+"startY")}" x2="{g.get(A+"endX")}" y2="{g.get(A+"endY")}">{stops}</linearGradient>')
                fill=f'url(#{gid})'
        if fill and fill.startswith('url'): attrs.append(f'fill="{fill}"')
        elif fill:
            c,a=color(fill); attrs.append(f'fill="{c}"');
            fa=float(el.get(A+'fillAlpha','1'))*a
            if fa<1: attrs.append(f'fill-opacity="{fa:.3f}"')
        else: attrs.append('fill="none"')
        sc=el.get(A+'strokeColor')
        if sc:
            c,a=color(sc); attrs.append(f'stroke="{c}"'); attrs.append(f'stroke-width="{el.get(A+"strokeWidth","1")}"')
            sa=float(el.get(A+'strokeAlpha','1'))*a
            if sa<1: attrs.append(f'stroke-opacity="{sa:.3f}"')
            for k,s in [('strokeLineCap','stroke-linecap'),('strokeLineJoin','stroke-linejoin')]:
                if el.get(A+k): attrs.append(f'{s}="{el.get(A+k)}"')
        if el.get(A+'fillType')=='evenOdd': attrs.append('fill-rule="evenodd"')
        out.append(f'<path {" ".join(attrs)}/>')
    elif tag=='clip-path':
        pass
def main(src_dir, catalog, names):
    for name in names:
        root=ET.parse(os.path.join(src_dir,name+'.xml')).getroot()
        if root.tag!='vector': print('skip',name,root.tag); continue
        w=dim(root.get(A+'width')); h=dim(root.get(A+'height'))
        vw=root.get(A+'viewportWidth'); vh=root.get(A+'viewportHeight')
        out=[]; grads=[]
        for ch in root: conv(ch,out,grads)
        svg=f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {vw} {vh}">'+(f'<defs>{"".join(grads)}</defs>' if grads else '')+''.join(out)+'</svg>'
        asset=name.rstrip('_')
        d=os.path.join(catalog,asset+'.imageset'); os.makedirs(d,exist_ok=True)
        open(os.path.join(d,asset+'.svg'),'w').write(svg)
        json.dump({"images":[{"filename":asset+".svg","idiom":"universal"}],"info":{"author":"xcode","version":1},
                   "properties":{"preserves-vector-representation":True}}, open(os.path.join(d,'Contents.json'),'w'), indent=2)
        print('ok',asset,w,h)
if __name__=='__main__': main(sys.argv[1], sys.argv[2], sys.argv[3:])
