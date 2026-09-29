"""Low-poly bronze statues of the downtown public art (nb-homes, build 3), replacing the unused 50k-triangle studies.

Each figure is posed from primitives (no rig, no voxel remesh): ~3-6k triangles, readable silhouette, correct pose and props.
  statue_max_heller     standing on a two-tier concrete plinth, double-breasted suit, bald with side hair, right hand
                        pointing forward, left hand in pocket (Bennett's photos, Heller Plaza, Main St)
  statue_joel_poinsett  standing in a long frock coat and cravat, holding a poinsettia, low granite drum
  statue_charles_townes seated on a bench (room beside him), glasses, open notebook on his knee
  sterling_high_memorial two students walking with books (boy with a stack at his hip, girl hugging hers) on a brick step base
Run: blender -b -P assets-src/build_bronze_lowpoly.py -- statue_max_heller statue_joel_poinsett statue_charles_townes sterling_high_memorial
Uses the existing bronze_atlas (steel = bronze, white = concrete/granite, wood = brick, gold = plaque letters).
"""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry,solve_joint
from neighborhood_export import finish
from build_civic_v2 import marker
from build_bronze_heroes import text_mesh,REFERENCE

B='steel'   # bronze region
def limb(g,a,b,c,radii,sides=8,region=B):
    a,b,c=Vector(a),Vector(b),Vector(c);pts=[];rs=[]
    for i in range(4):t=i/4;pts.append(a.lerp(b,t));rs.append(radii[0]+(radii[1]-radii[0])*t)
    pts.append(b);rs.append(radii[1])
    for i in range(1,5):t=i/4;pts.append(b.lerp(c,t));rs.append(radii[1]+(radii[2]-radii[1])*t)
    g.tube(pts,rs,region,None,sides)

def head(g,c,scale=1.0,bald=False,hair='cap',glasses=False,tilt=0.0,ears=True):
    x,y,z=c;s=scale
    g.ellipsoid((x,y,z),(.083*s,.098*s,.115*s),B,None,14,8)                       # skull
    g.ellipsoid((x,y+.05*s,z-.055*s),(.07*s,.06*s,.075*s),B,None,10,6)            # jaw / chin
    g.ellipsoid((x,y+.095*s,z-.012*s),(.016*s,.024*s,.030*s),B,None,8,5)          # nose
    for sg in (-1,1):
        if ears:g.ellipsoid((x+sg*.085*s,y-.005*s,z-.01*s),(.012*s,.02*s,.032*s),B,None,6,4)
    if hair=='cap':g.ellipsoid((x,y-.012*s,z+.03*s),(.088*s,.098*s,.092*s),B,None,14,8)
    elif hair=='sides':
        for sg in (-1,1):g.ellipsoid((x+sg*.078*s,y-.02*s,z+.005*s),(.018*s,.055*s,.045*s),B,None,8,5)
    elif hair=='swept':
        g.ellipsoid((x,y-.015*s,z+.035*s),(.09*s,.10*s,.088*s),B,None,14,8)
        for sg in (-1,1):g.ellipsoid((x+sg*.085*s,y+.02*s,z-.025*s),(.014*s,.03*s,.045*s),B,None,6,4)   # sideburns
    elif hair=='pony':
        g.ellipsoid((x,y-.012*s,z+.03*s),(.088*s,.098*s,.092*s),B,None,14,8)
        g.tube([(x,y-.09*s,z+.05*s),(x,y-.15*s,z-.02*s),(x,y-.15*s,z-.14*s)],[.03*s,.035*s,.015*s],B,None,8)
    if glasses:
        for sg in (-1,1):g.torus((x+sg*.038*s,y+.093*s,z+.02*s),.024*s,.0035*s,'dark_paint',None,14,5,axis='X')
        g.rod((x-.014*s,y+.095*s,z+.022*s),(x+.014*s,y+.095*s,z+.022*s),.003*s,'dark_paint',None,5)

def stand_body(g,hip,legs,arms,coat='suit',s=1.0,lean=0.0,width=1.0):
    """hip = (x,y,z) pelvis centre; legs/arms = {'L':target,'R':target} ankles / wrists (absolute); returns neck top."""
    hx,hy,hz=hip;up=lambda z:hz+(z-.93)*s
    L=[.44*s,.44*s];A=[.30*s,.27*s]
    top=Vector((hx,hy+lean,up(1.50)))
    pts=[(hx,hy,hz),(hx,hy+lean*.3,up(1.10)),(hx,hy+lean*.6,up(1.28)),(hx,hy+lean*.9,up(1.42)),(top.x,top.y,up(1.50))]
    rs=[(.170*width*s,.115*s),(.165*width*s,.112*s),(.190*width*s,.118*s),(.200*width*s,.112*s),(.055*s,.052*s)]
    g.tube(pts,rs,B,None,12)
    g.ellipsoid((hx,hy+lean*.85,up(1.43)),(.215*width*s,.12*s,.075*s),B,None,12,6)            # shoulders
    if coat=='frock':                                                                            # long skirt of the coat
        g.tube([(hx,hy,hz+.02),(hx,hy,hz-.20*s),(hx,hy,hz-.42*s)],[(.20*s,.13*s),(.235*s,.16*s),(.27*s,.18*s)],B,None,12)
    elif coat=='suit':
        g.tube([(hx,hy,hz+.12),(hx,hy,hz-.10*s),(hx,hy,hz-.26*s)],[(.20*width*s,.13*s),(.218*width*s,.15*s),(.212*width*s,.145*s)],B,None,12)
    elif coat=='skirt':
        g.tube([(hx,hy,hz+.05),(hx,hy,hz-.12*s),(hx,hy,hz-.30*s)],[(.16*s,.11*s),(.19*s,.14*s),(.22*s,.16*s)],B,None,12)
    for sd,sg in (('L',-1),('R',1)):
        hp=Vector((hx+sg*.092*s,hy,hz-.02*s));ank=Vector(legs[sd]);kn=solve_joint(hp,ank,L[0],L[1],(0,1,0))
        limb(g,hp,kn,ank,(.095*s,.072*s,.052*s),9)
        g.box((ank.x,ank.y+.06*s,ank.z-.04*s),(.095*s,.26*s,.07*s),B,None,bevel=.02,bevel_segments=1)   # shoe
        sh=Vector((hx+sg*.205*width*s,hy+lean*.85,up(1.42)));wr=Vector(arms[sd])
        if (wr-sh).length>(A[0]+A[1])*.97:wr=sh+(wr-sh).normalized()*(A[0]+A[1])*.97
        el=solve_joint(sh,wr,A[0],A[1],(sg*.35,-1,0))
        limb(g,sh,el,wr,(.062*s,.05*s,.04*s),8)
        g.ellipsoid((wr.x,wr.y+.03*s,wr.z-.05*s),(.038*s,.05*s,.07*s),B,None,8,5)               # hand
    g.tube([(top.x,top.y,top.z-.02),(top.x,top.y+.01,top.z+.09*s)],[.05*s,.045*s],B,None,8)      # neck
    return Vector((top.x,top.y,top.z+.10*s))

def suit_details(g,hip,lean,s=1.0,double=True):
    hx,hy,hz=hip;up=lambda z:hz+(z-.93)*s
    for sg in (-1,1):   # lapels
        pts=[(sg*.03,.118,up(1.47)),(sg*.115,.128,up(1.40)),(sg*.08,.135,up(1.28)),(sg*.02,.137,up(1.12))]
        g.tube([(hx+p[0],hy+lean*.85+p[1]-.0,p[2]) for p in pts],[.012*s]*4,B,None,6)
    g.box((hx,hy+.128+lean*.7,up(1.36)),(.03*s,.012*s,.22*s),'dark_paint',None)   # tie
    for r in ((.6,.9,1.2) if double else (.7,1.1)):
        for sg in ((-1,1) if double else (0,)):
            g.ellipsoid((hx+sg*.07*s,hy+.140+lean*.5,up(1.05+r*.09)),(.011*s,.006*s,.011*s),'gold',None,6,4)

def plinth_boxes(g,tiers,z0=0.0):
    z=z0
    for w,d,h in tiers:g.box((0,0,z+h/2),(w,d,h),'white',None,bevel=.01,bevel_segments=1);z+=h
    return z

def heller(g):
    z=plinth_boxes(g,[(2.3,1.9,.20),(1.6,1.4,.20)])
    g.box((0,0,z+.02),(1.05,.95,.04),B,None,bevel=.006,bevel_segments=1);z+=.04
    hip=(0,-.02,z+.94)
    legs={'R':(.30,.12,z+.09),'L':(-.11,-.04,z+.09)}
    arms={'R':(.30,.34,z+1.16),'L':(-.19,.06,z+.90)}
    n=stand_body(g,hip,legs,arms,'suit',1.0,lean=-.02)
    g.ellipsoid((.33,.44,z+1.20),(.02,.045,.02),B,None,6,4)   # pointing finger
    head(g,(n.x,n.y+.005,n.z),1.0,hair='sides',ears=True)
    suit_details(g,hip,-.02)
    text_mesh(g,'THE HONORABLE MAX HELLER',(0,.705,.28),.05);text_mesh(g,'MAYOR OF GREENVILLE 1971-1979',(0,.705,.245),.035)
    return z

def poinsett(g):
    g.box((0,0,.10),(1.7,1.7,.20),'white',None,bevel=.01,bevel_segments=1)
    g.rod((0,0,.20),(0,0,.62),.62,'white',None,20,radius2=.56,segments=1)
    z=.62;g.box((0,0,z+.02),(.95,.85,.04),B,None,bevel=.006,bevel_segments=1);z+=.04
    hip=(0,0,z+.94);legs={'R':(.14,.06,z+.09),'L':(-.13,-.06,z+.09)}
    arms={'R':(.16,.36,z+1.14),'L':(-.24,.10,z+.98)}
    n=stand_body(g,hip,legs,arms,'frock',1.0,lean=.01)
    # cravat, lapels and the pot of poinsettia held at chest height
    g.ellipsoid((n.x,n.y+.075,n.z-.09),(.05,.035,.045),B,None,8,5)
    for sg in (-1,1):g.tube([(sg*.02,.12,z+1.46),(sg*.12,.135,z+1.36),(sg*.06,.14,z+1.15)],[.012]*3,B,None,6)
    px,py,pz=.16,.42,z+1.22
    g.rod((px,py,pz-.13),(px,py,pz-.02),.055,B,None,10,radius2=.075,segments=1)
    for k in range(8):
        a=k*math.tau/8;g.ellipsoid((px+.085*math.cos(a),py+.085*math.sin(a),pz+.02),(.065,.03,.012),B,None,6,4)
    for k in range(5):
        a=k*math.tau/5+.3;g.ellipsoid((px+.04*math.cos(a),py+.04*math.sin(a),pz+.05),(.045,.022,.012),B,None,6,4)
    head(g,(n.x,n.y+.01,n.z),1.0,hair='swept')
    text_mesh(g,'JOEL ROBERTS POINSETT',(0,.865,.10),.055)
    return z

def townes(g):
    g.box((0,0,.05),(2.4,1.5,.10),'white',None,bevel=.01,bevel_segments=1)
    for x in (-.9,.9):
        for y in (-.2,.2):g.box((x,y,.30),(.09,.09,.40),'dark_paint',None)
    for y in (-.22,-.11,0,.11,.22):g.box((0,y,.53),(2.1,.09,.04),'wood',None,bevel=.006,bevel_segments=1)
    for j in range(4):g.box((0,-.30-j*.02,.66+j*.08),(2.1,.04,.055),'wood',None,bevel=.006,bevel_segments=1)   # back slats
    g.box((-.9,-.30,.72),(.06,.06,.5),'dark_paint',None);g.box((.9,-.30,.72),(.06,.06,.5),'dark_paint',None)
    hx=.45;hz=.62                                        # seated: thigh forward, shin down
    s=1.0;lean=.10
    hip=Vector((hx,-.04,hz))
    pts=[(hx,-.04,hz),(hx,-.02,hz+.18),(hx,.02,hz+.36),(hx,.06,hz+.50),(hx,.09,hz+.57)]
    rs=[(.17,.12),(.165,.115),(.19,.12),(.20,.115),(.055,.052)]
    g.tube(pts,rs,B,None,12);g.ellipsoid((hx,.06,hz+.47),(.215,.12,.075),B,None,12,6)
    g.tube([(hx,-.04,hz+.04),(hx,.10,hz+.02)],[(.19,.125),(.185,.14)],B,None,12)     # jacket skirt on the seat
    for sg in (-1,1):
        hp=Vector((hx+sg*.09,-.03,hz));kn=Vector((hx+sg*.10,.40,hz+.02));an=Vector((hx+sg*.11,.44,.13))
        limb(g,hp,kn,an,(.085,.062,.045),9)
        g.box((an.x,an.y+.06,an.z-.06),(.095,.26,.07),B,None,bevel=.02,bevel_segments=1)
    for sd,sg,wr in (('L',-1,(hx-.08,.36,hz+.30)),('R',1,(hx+.12,.38,hz+.28))):
        sh=Vector((hx+sg*.205,.07,hz+.47));wr=Vector(wr);el=solve_joint(sh,wr,.30,.27,(sg*.35,-1,0))
        limb(g,sh,el,wr,(.058,.046,.036),8);g.ellipsoid((wr.x,wr.y+.03,wr.z-.03),(.038,.05,.05),B,None,8,5)
    g.tube([(hx,.09,hz+.55),(hx,.11,hz+.66)],[.05,.045],B,None,8)
    g.box((hx+.02,.42,hz+.34),(.26,.03,.22),'dark_paint',None,bevel=.006,bevel_segments=1)      # open notebook
    g.box((hx+.02,.44,hz+.34),(.24,.005,.20),'white',None)
    head(g,(hx,.12,hz+.78),1.0,hair='cap',glasses=True)
    for k in range(3):g.tube([(hx-.02,.055,hz+.20+k*.08),(hx-.04,.02,hz+.20+k*.08)],[.006,.006],B,None,4)  # jacket creases
    marker('seat',(-.55,0,.55))
    text_mesh(g,'CHARLES H. TOWNES',(0,.76,.10),.055)
    return 0

def student(g,ox,oy,girl,phase,zb=.29):
    s=.90 if girl else .93
    hip=(ox,oy,.86*s+zb);stride=.16
    legs={'L':(ox-.10,oy+stride*phase,.07+zb),'R':(ox+.10,oy-stride*phase,.07+zb)}
    if girl:arms={'R':(ox+.08,oy+.22,.98*s+.12+zb),'L':(ox-.10,oy+.20,.90*s+.14+zb)}
    else:arms={'R':(ox+.24,oy+.05,.80*s+zb),'L':(ox-.24,oy+.0,.72*s+zb)}
    n=stand_body(g,hip,legs,arms,'skirt' if girl else 'suit',s,lean=.03,width=.90 if girl else .95)
    head(g,(n.x,n.y+.005,n.z),.92 if girl else .95,hair='pony' if girl else 'cap')
    if girl:
        for k in range(3):g.box((ox,oy+.19,.98*s+.12+k*.035+zb),(.22,.035,.28),'dark_paint' if k%2 else 'gold',None,bevel=.004,bevel_segments=1)
    else:
        for k in range(3):g.box((ox-.27,oy+.02,.72*s+.02+k*.04+zb),(.24,.18,.038),'dark_paint' if k%2 else 'gold',None,bevel=.004,bevel_segments=1)

def sterling(g):
    for j in range(2):g.box((0,-.15*j,.07+.14*j),(3.3-.4*j,1.7-.3*j,.14),'wood',None,bevel=.006,bevel_segments=1)
    g.box((0,.83,.10),(1.6,.04,.16),'gold',None)
    z=.28
    g.box((0,0,z+.005),(2.6,1.2,.01),'white',None)
    student(g,-.42,-.05,False,1);student(g,.42,.05,True,-1)
    for x in (-1.2,1.2):g.box((x,.25,.30),(.32,1.1,.6),'wood',None,bevel=.006,bevel_segments=1)
    text_mesh(g,'STERLING HIGH SCHOOL',(0,.851,.10),.075)
    return z

FIG={'statue_max_heller':heller,'statue_joel_poinsett':poinsett,'statue_charles_townes':townes,'sterling_high_memorial':sterling}
def main(name):
    P.reset();mat=P.material(name,P.OUT/'props','bronze_atlas');g=Geometry();FIG[name](g)
    # a coarse collider: the base footprint to head height
    c=Geometry();ext={'statue_max_heller':(2.3,1.9,2.4),'statue_joel_poinsett':(1.7,1.7,2.5),'statue_charles_townes':(2.4,1.5,1.5),'sterling_high_memorial':(3.3,1.7,2.0)}[name]
    c.box((0,0,ext[2]/2),ext,'steel');g.object('statue',mat);c.object('structure-colonly',mat)
    meta={'family':'downtown bronze heroes (low-poly)','reference':REFERENCE,'representation':'Original low-poly modeled study from Bennett photographs and public descriptions; approximate likeness, not a scan','double_sided':True,'lod1_target_triangles':0}
    finish('props',name,meta,'bronze_atlas')

if __name__=='__main__':
    for name in sys.argv[sys.argv.index('--')+1:]:main(name)
