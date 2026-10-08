#!/usr/bin/env python3
"""Davenport Apartments: original brick facade over the surveyed U-shaped City mass.
Reference: SCDAH National Register S10817723022 (three stories, paired entrances,
stone elliptical porch arches, brick pillars, denticulated cornice and parapet).
Run: python3 assets-src/downtown/build_davenport.py
"""
import json
import math
from pathlib import Path
from shapely.geometry import Polygon, Point
from shapely.geometry.polygon import orient
from v3_hero_facades import Mesh, color
import glb

ROOT = Path(__file__).resolve().parents[2]
SLUG = 'dt_p0530_m0427'
REFERENCE = 'https://www.nationalregister.sc.gov/greenville/S10817723022/index.htm'

def main():
    cat = json.loads((ROOT / 'game/assets/v2/downtown/downtown_catalog.json').read_text())
    b = next(b for b in cat['buildings'] if b['slug'] == SLUG)
    poly = orient(max((Polygon(r).buffer(0) for r in b['footprint']), key=lambda p: p.area), sign=1)
    x0, _, z0 = b['position']; h = b['height_m']; mesh = Mesh()
    brick, stone, glass, frame = map(color, ['#854C38', '#D6C8AB', '#34464B', '#DBD0B9'])
    coords = list(poly.exterior.coords)
    for (ax, az), (bx, bz) in zip(coords, coords[1:]):
        length = math.hypot(bx-ax, bz-az)
        if length < 1.0: continue
        ux, uz = (bx-ax)/length, (bz-az)/length; nx, nz = uz, -ux
        def p(t, y, depth=.08): return (ax+ux*t-x0+nx*depth, y, az+uz*t-z0+nz*depth)
        def panel(lo, hi, bottom, top, depth, tint):
            mesh.quad(p(lo,bottom,depth), p(hi,bottom,depth), p(hi,top,depth), p(lo,top,depth), (nx,0,nz), tint)
        def relief(lo, hi, bottom, top, depth, tint):
            panel(lo,hi,bottom,top,depth,tint)
            mesh.quad(p(lo,bottom,.08),p(lo,bottom,depth),p(lo,top,depth),p(lo,top,.08),(-ux,0,-uz),tint)
            mesh.quad(p(hi,bottom,depth),p(hi,bottom,.08),p(hi,top,.08),p(hi,top,depth),(ux,0,uz),tint)
            mesh.quad(p(lo,top,depth),p(hi,top,depth),p(hi,top,.08),p(lo,top,.08),(0,1,0),tint)
        panel(0,length,0,h,.08,brick)
        relief(0,length,.12,.55,.19,stone)
        relief(0,length,h-1.2,h-.93,.30,stone)
        relief(0,length,h-.9,h-.68,.43,stone)
        relief(0,length,h-.65,h+.12,.22,brick)
        for i in range(max(1,int(length/.55))):
            t=(i+.5)*length/max(1,int(length/.55))
            relief(max(0,t-.11),min(length,t+.11),h-1.55,h-1.18,.31,stone)
        bays=max(1,int(length/3.4)); spacing=length/bays
        for floor in range(3):
            bottom=1.0+floor*4.3; top=bottom+2.25
            if top > h-1.6: continue
            for i in range(bays):
                centre=(i+.5)*spacing; width=min(1.25,spacing*.55); lo=centre-width/2; hi=centre+width/2
                panel(lo-.11,hi+.11,bottom-.1,top+.1,.16,frame)
                panel(lo,hi,bottom,top,.19,glass)
                relief(lo-.2,hi+.2,bottom-.18,bottom-.04,.36,stone)
                relief(lo-.15,hi+.15,top+.05,top+.26,.27,stone)
                panel(centre-.035,centre+.035,bottom,top,.22,frame)
                panel(lo,hi,bottom+1.06,bottom+1.14,.22,frame)
        # The two short north-facing wings frame the open courtyard at Washington.
        if nz < -.7 and 9 < length < 18 and (az+bz)*.5 < -435:
            relief(.3,length-.3,3.15,3.5,2.15,stone)
            for t in [.7,length*.5,length-.7]:
                relief(t-.24,t+.24,.55,2.7,2.0,brick)
                relief(t-.32,t+.32,2.55,2.78,2.08,stone)
            for lo,hi in [(.95,length*.5-.25),(length*.5+.25,length-.95)]:
                centre=(lo+hi)*.5; radius=(hi-lo)*.5
                for seg in range(16):
                    a=seg*math.pi/16; c=(seg+1)*math.pi/16
                    v0=p(centre+radius*math.cos(a),2.45+.60*math.sin(a),2.08)
                    v1=p(centre+radius*math.cos(c),2.45+.60*math.sin(c),2.08)
                    v2=p(centre+(radius+.16)*math.cos(c),2.45+.82*math.sin(c),2.08)
                    v3=p(centre+(radius+.16)*math.cos(a),2.45+.82*math.sin(a),2.08)
                    mesh.quad(v0,v1,v2,v3,(nx,0,nz),stone)
                panel(centre-.55,centre+.55,.55,2.6,.21,color('#47392E'))
    path=ROOT/'game/assets/v3/heroes/davenport.glb'
    size=glb.write(path,[mesh.glb_mesh('davenport')],material_name='v3_hero_original_vertex_colour')
    manifest=ROOT/'game/data/v3_hero_facades.json'; data=json.loads(manifest.read_text())
    anchor=poly.representative_point(); assert poly.covers(anchor)
    entry=dict(id='davenport',massing_slug=SLUG,model='res://assets/v3/heroes/davenport.glb',style='brown_brick',reference=REFERENCE,
        builder='assets-src/downtown/build_davenport.py',anchor_xz=[round(anchor.x,3),round(anchor.y,3)],position=b['position'],
        height_m=h,area_m2=round(poly.area,1),anchor_in_footprint=True,anchor_to_centroid_m=round(math.dist([anchor.x,anchor.y],[x0,z0]),2),triangles=len(mesh.idx)//3,bytes=size)
    data['entries']=[e for e in data['entries'] if e['id']!='davenport']+[entry]
    manifest.write_text(json.dumps(data,indent=2)+'\n')
    print('Davenport',entry['triangles'],'triangles;',size,'bytes')
if __name__ == '__main__': main()
