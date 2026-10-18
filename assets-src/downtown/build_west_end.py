#!/usr/bin/env python3
"""Original West End architecture, registered to the City's surveyed massings.

python3 assets-src/downtown/build_west_end.py --write
References inform geometry only; no downloaded photographs ship with the game.
The original roof/collision hulls and open apartment courtyard are retained.
"""
import json
import math
import sys
from pathlib import Path

from shapely.geometry import Polygon
from shapely.geometry.polygon import orient
from v3_hero_facades import Mesh, color
import glb

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
import srs_write_gate

BRICK, STONE, DARK, GLASS, WHITE, GRAY = map(color, [
    '#95583F', '#DCCDB2', '#242D30', '#415D67', '#E6E2D7', '#414B50'])


class Wall:
    def __init__(self, mesh, a, b, origin):
        self.mesh = mesh
        self.ax, self.az = a
        self.x0, _, self.z0 = origin
        self.length = math.dist(a, b)
        self.ux, self.uz = (b[0]-a[0])/self.length, (b[1]-a[1])/self.length
        self.nx, self.nz = self.uz, -self.ux

    def p(self, t, y, d):
        return (self.ax+self.ux*t+self.nx*d-self.x0, y,
                self.az+self.uz*t+self.nz*d-self.z0)

    def panel(self, lo, hi, bottom, top, depth, tint):
        if hi <= lo or top <= bottom:
            return
        self.mesh.quad(self.p(lo,bottom,depth),self.p(hi,bottom,depth),
                       self.p(hi,top,depth),self.p(lo,top,depth),(self.nx,0,self.nz),tint)

    def block(self, lo, hi, bottom, top, depth, tint, back=.07):
        self.panel(lo,hi,bottom,top,depth,tint)
        for t, normal in [(lo,(-self.ux,0,-self.uz)),(hi,(self.ux,0,self.uz))]:
            self.mesh.quad(self.p(t,bottom,back),self.p(t,bottom,depth),
                           self.p(t,top,depth),self.p(t,top,back),normal,tint)
        for y, normal in [(bottom,(0,-1,0)),(top,(0,1,0))]:
            self.mesh.quad(self.p(lo,y,back),self.p(hi,y,back),
                           self.p(hi,y,depth),self.p(lo,y,depth),normal,tint)

    def window(self, centre, bottom, width=1.05, height=2.1, trim=DARK):
        lo, hi = centre-width/2, centre+width/2
        self.block(lo-.07,hi+.07,bottom-.07,bottom+height+.07,.23,trim)
        self.panel(lo,hi,bottom,bottom+height,.245,GLASS)
        self.block(centre-.026,centre+.026,bottom,bottom+height,.29,DARK)
        self.block(lo,hi,bottom+height*.46,bottom+height*.46+.045,.29,DARK)
        self.block(lo-.10,hi+.10,bottom-.12,bottom-.04,.34,STONE)

    def rail(self, lo, hi, y, depth):
        self.block(lo,hi,y+1.0,y+1.045,depth,DARK,back=depth-.045)
        self.block(lo,hi,y+.10,y+.14,depth,DARK,back=depth-.04)
        for i in range(max(2,math.ceil((hi-lo)/.18))+1):
            t=lo+(hi-lo)*i/max(2,math.ceil((hi-lo)/.18))
            self.block(t-.013,t+.013,y+.12,y+1.02,depth,DARK,back=depth-.026)

    def balcony(self, lo, hi, y, depth=1.05):
        self.block(lo-.08,hi+.08,y-.12,y,depth,STONE)
        self.rail(lo,hi,y,depth)
        for t in [lo,hi]:
            self.block(t-.025,t+.025,y+.95,y+1.0,depth,DARK)

    def arch(self, centre, bottom, width, height):
        # Dark recessed opening, radial brick voussoirs and a projecting stone sill.
        radius=width/2
        spring=bottom+height-radius*.48
        self.panel(centre-radius,centre+radius,bottom,bottom+height,.255,DARK)
        for i in range(20):
            a=i*math.pi/20; b=(i+1)*math.pi/20
            def q(angle,r,dy): return self.p(centre+r*math.cos(angle),spring+dy*math.sin(angle),.48)
            # Brick spandrels cover the square corners above the opening. This
            # keeps the visible recess arched rather than a dark rectangle.
            self.mesh.quad(q(a,radius,radius*.48),q(b,radius,radius*.48),
                           self.p(centre+radius*math.cos(b),bottom+height+.18,.48),
                           self.p(centre+radius*math.cos(a),bottom+height+.18,.48),
                           (self.nx,0,self.nz),BRICK)
            self.mesh.quad(q(a,radius,radius*.48),q(b,radius,radius*.48),
                           q(b,radius+.17,radius*.48+.17),q(a,radius+.17,radius*.48+.17),
                           (self.nx,0,self.nz),STONE if i in [9,10] else BRICK)
        for t in [centre-radius,centre+radius]:
            self.block(t-.10,t+.10,bottom,spring,.48,BRICK)
        self.balcony(centre-radius+.08,centre+radius-.08,bottom,.75)


def build(building, apartment=False, wing=False):
    poly=orient(max((Polygon(r).buffer(0) for r in building['footprint'] if len(r)>3),key=lambda p:p.area),sign=1)
    # Keep surveyed wall locations: simplifying would expose the original massing
    # through the skin at re-entrant corners and change courtyard clearances.
    mesh=Mesh(); h=building['height_m']
    ground=max(.2,building['grade_y']-building['position'][1])
    coords=list(poly.exterior.coords)
    for a,b in zip(coords,coords[1:]):
        if math.dist(a,b)<.55:
            continue
        w=Wall(mesh,a,b,building['position']); L=w.length
        courtyard=apartment and w.nz>.25 and (a[1]+b[1])/2<480
        gray=wing or (apartment and ((a[0]+b[0])/2 < -635 or (a[0]+b[0])/2 > -534))
        tint=WHITE if courtyard else GRAY if gray else BRICK
        w.panel(0,L,-.12,h+.10,.10,tint)
        w.block(0,L,ground-.1,ground+.30,.24,STONE)
        w.block(0,L,h-.25,h+.06,.32,STONE)
        w.block(0,L,h+.06,h+.20,.43,WHITE)
        if L<2.3:
            continue
        if apartment:
            # Six levels on the low Field Street side; the grade conceals part of
            # the lower level on Markley. White balcony bays face the courtyard.
            bays=max(1,round(L/4.3)); spacing=L/bays
            for floor in range(5):
                y=h-3.10-floor*3.12
                if y<ground+.45:
                    continue
                for i in range(bays):
                    c=(i+.5)*spacing
                    if spacing>3.5:
                        for off in [-.65,.65]: w.window(c+off,y,.95,2.15)
                    else: w.window(c,y,min(1.3,spacing*.46),2.15)
                    if spacing>3.6 and (i%3==1 or courtyard):
                        w.balcony(c-1.25,c+1.25,y-.20,1.2 if courtyard else .85)
            for i in range(bays):
                c=(i+.5)*spacing
                w.panel(c-spacing*.38,c+spacing*.38,ground+.35,max(ground+1.6,h-15.9),.21,GLASS)
                w.block(c-.04,c+.04,ground+.35,max(ground+1.6,h-15.9),.29,DARK)
                if not courtyard and L>6:
                    w.block(c-spacing*.43,c+spacing*.43,max(ground+2,h-15.8),max(ground+2,h-15.8)+.16,1.0,DARK)
            if gray:
                for y in [h-3.3,h-6.42,h-9.54,h-12.66]: w.block(0,L,y,y+.055,.18,DARK)
        else:
            bays=max(1,round(L/6.6)); spacing=L/bays
            front=w.nz>.6
            # Brick piers, pale columns and a covered retail arcade at Bex.
            for y in [ground+4.0,h-4.4]: w.block(0,L,y,y+.16,.45,STONE)
            w.block(0,L,ground+3.85,ground+4.0,1.25 if front else .45,DARK)
            for i in range(bays):
                c=(i+.5)*spacing
                w.panel(c-spacing*.41,c+spacing*.41,ground+.28,ground+3.55,.20,GLASS)
                w.block(c-.05,c+.05,ground+.25,ground+3.55,.29,DARK)
                for t in [i*spacing+.18,(i+1)*spacing-.18]:
                    w.block(t-.16,t+.16,ground+.10,ground+3.85,.90 if front else .37,BRICK)
                    if front:
                        w.block(t-.23,t+.23,ground+.1,ground+.55,1.16,STONE)
                        w.block(t-.12,t+.12,ground+.55,ground+3.65,1.10,STONE)
                levels=2 if wing else 3
                for floor in range(levels):
                    y=ground+4.7+floor*3.85
                    if y+2.75>h-.55: continue
                    if floor==2 and spacing>4.3 and not wing:
                        for off in [-spacing*.23,spacing*.23]: w.arch(c+off,y,spacing*.37,2.85)
                    else:
                        for off in [-spacing*.26,0,spacing*.26]: w.window(c+off,y,min(1.08,spacing*.19),2.55,STONE)
                        if floor==1 and front: w.rail(c-spacing*.40,c+spacing*.40,y-.05,.65)
                w.block(i*spacing,i*spacing+.20,ground+4.15,h-.35,.30,BRICK if not wing else GRAY)
            if not wing:
                for i in range(max(1,round(L/.65))):
                    c=(i+.5)*L/max(1,round(L/.65))
                    w.block(c-.12,c+.12,h-.65,h-.25,.39,STONE)
    return mesh,poly


def main():
    srs_write_gate.require('three West End hero skins and facade manifest')
    catalog=json.loads((ROOT/'game/assets/v2/downtown/downtown_catalog.json').read_text())
    manifest=ROOT/'game/data/v3_hero_facades.json'; data=json.loads(manifest.read_text())
    targets=[('408_jackson','dt_m0571_p0485',True,False,'https://seamonwhiteside.com/408-jackson/'),
             ('custom_house','dt_m0510_p0151',False,False,'https://bex.cafe/contact/'),
             ('custom_house_wing','dt_m0488_p0145',False,True,'https://www.palmettopark.com/greenville/the-custom-house')]
    for id,slug,apartment,wing,reference in targets:
        b=next(b for b in catalog['buildings'] if b['slug']==slug)
        mesh,poly=build(b,apartment,wing)
        path=ROOT/f'game/assets/v3/heroes/{id}.glb'
        size=glb.write(path,[mesh.glb_mesh(id)],material_name='west_end_original_vertex_colour')
        anchor=poly.representative_point()
        entry=dict(id=id,massing_slug=slug,model=f'res://assets/v3/heroes/{id}.glb',style='brown_brick',
                   reference=reference,builder='assets-src/downtown/build_west_end.py',
                   anchor_xz=[round(anchor.x,3),round(anchor.y,3)],position=b['position'],height_m=b['height_m'],
                   area_m2=round(poly.area,1),anchor_in_footprint=True,
                   anchor_to_centroid_m=round(math.dist([anchor.x,anchor.y],[b['position'][0],b['position'][2]]),2),
                   triangles=len(mesh.idx)//3,bytes=size)
        data['entries']=[e for e in data['entries'] if e['id']!=id]+[entry]
        print(id,entry['triangles'],'triangles',size,'bytes')
    manifest.write_text(json.dumps(data,indent=2)+'\n')


if __name__=='__main__': main()
