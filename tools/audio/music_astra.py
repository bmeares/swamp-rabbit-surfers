#!/usr/bin/env python3
"""Five small rides. Run python3 music_astra.py [--audit | --measure | track ...].
Only the five Vorbis loops and their manifest are written, beside this script.
Requires the game's existing CC0 samples, numpy, scipy, ffmpeg and ffprobe.
"""
import sys
sys.dont_write_bytecode = True
import os
for var in ('OPENBLAS_NUM_THREADS','OMP_NUM_THREADS','MKL_NUM_THREADS'):
    os.environ[var] = '1'
from pathlib import Path
import hashlib, json, subprocess
import numpy as np
from scipy import signal
HERE = Path(__file__).resolve().parent
ROOT = next(p for p in HERE.parents if (p/'tools/audio/music_synth.py').is_file())
sys.path.insert(0, str(ROOT/'tools/audio'))
import sampler as S
import music_synth as M
from sampler import SR
from music_directions import fold_loop


def decode(path):
    raw = subprocess.check_output(['ffmpeg', '-v','error','-threads','1','-i',str(path),
        '-filter_threads','1','-af','aresample=resampler=soxr:precision=28,asetpts=N/SR/TB','-ar',str(SR),
        '-ac','2','-f','f32le','-'])
    return np.frombuffer(raw,'<f4').reshape(-1,2)


def read_only(path):
    st = os.stat(path)
    key = hashlib.sha1(("%s|%d|%d" % (os.path.abspath(path), st.st_size, int(st.st_mtime))).encode()).hexdigest()[:16]
    cp = Path(S.CACHE)/(key + '.npy')
    return np.load(cp) if cp.exists() else decode(path)


S.decode = read_only


def measure(path):
    x = decode(path).astype(float)
    f,p = signal.welch(x.mean(1), SR, nperseg=8192)
    bands = np.histogram(f,[0,80,160,320,640,1280,2560,5120,24000],weights=p)[0]
    rms = np.sqrt(np.mean(x[:len(x)//SR*SR].reshape(-1,2*SR)**2,1))
    jump = np.abs(x[0]-x[-1]).max()
    p99 = np.percentile(np.abs(np.diff(x[:SR],axis=0)),99)
    print(path.stem,'centroid', round(S.centroid(x)), 'bands %',np.round(100*bands/p.sum(),2),
          '1s rms dB', np.round(20*np.log10(np.percentile(rms,[0,10,50,90,100])),1),
          'join/p99',round(jump/p99,2), 'LR dB',round(10*np.log10((x[:,0]**2).sum()/(x[:,1]**2).sum()),2),flush=True)

# Score notation. Each column is an eighth. Lowercase starts at middle C,
# uppercase an octave higher, a dash ties and a dot damps. H F#, I C#,
# J G#, K D#, U Bb, V Eb, W Ab, R Db, Z Gb. Letter case applies to all.
PITCH = dict(zip("cdefgabhijkuvwrz", [0,2,4,5,7,9,11,6,1,8,3,10,3,8,1,6]))
def pitch(c):
    return (72 if c.isupper() else 60) + PITCH[c.lower()]


class Song:
    def __init__(self, title, seed, bpm, beats=4, swing=.5, target=-20.5,
                 room=(1.65,.26), quality=2, shelves=(), piano_bass=1.28):
        self.title,self.seed,self.bpm,self.beats = title,seed,bpm,beats
        self.swing,self.target,self.room,self.quality = swing,target,room,quality
        self.shelves,self.piano_bass=shelves,piano_bass
        self.chart,self.events,self.hits,self.lead = [],[],[],{}
        self.staves = {}

    def section(self, chords, line, voice, level=1, transpose=0):
        start = len(self.chart)
        bars = chords.split()
        self.chart.extend(bars)
        if line:
            self.write(start, line, voice, level, transpose, len(bars))
        return start

    def write(self, start, line, voice, level=.7, transpose=0, count=None, part='reply'):
        bars = line.split()
        if count:
            assert len(bars)==count, (start,bars)
            part='theme'
        w = self.beats*2
        for i,b in enumerate(bars):
            assert len(b)==w,(start+i,b)
            if count:
                self.lead[start+i] = b
        row = ''.join(bars)
        for j,c in enumerate(row):
            if c in '-.':
                continue
            i,e = divmod(j,w)
            length = 1
            while j+length<len(row) and row[j+length]=='-':
                length+=1
            # Give each gesture a high point, then lift before a breath.
            v = voice[i % len(voice)] if isinstance(voice,list) else voice
            shape = 1 + .085*np.sin(np.pi*((i%4)+e/w)/3.7)
            shape *= 1.05 if e==0 else (1.0 if e in (3,4) else .94)
            if j+length==len(row) or row[j+length]=='.':
                shape *= .92
            if length==1:
                shape *= .92
            if j and row[j-1]=='.':
                shape *= 1.035
            self.note(start+i,e/2,v,pitch(c)+transpose,length/2,level*shape,part)

    def note(self,b,t,v,m,d,g,part='inner',delay=0):
        self.events.append((b*self.beats+t,v,m,d,g,part,delay))

    def rhythm(self,b,pattern,level):
        for i,c in enumerate(pattern):
            if c!='.':
                self.hits.append((b*self.beats+i/2,c,level))

    def audit(self):
        n=len(self.chart)
        print(self.title,n,'bars',len(set(self.lead.values())),'different tune bars of',len(self.lead))
        events=sorted(self.events)
        misses=[]; clashes=[]; dense=[]; doubles=[]
        for ix,(t,v,m,d,g,part,delay) in enumerate(events):
            b=int(t//self.beats)
            assert 0<=b<n,(t,v,m)
            chord=self.staves[self.chart[b]]
            if part=='theme' and t%self.beats in (0, (1.5 if self.beats==3 else 2)):
                if m%12 not in [p%12 for p in chord]:
                    misses.append((b+1,self.chart[b],m))
            for t2,v2,m2,d2,g2,part2,_ in events[ix+1:]:
                if t2>=t+d-.08: break
                delta=abs(m2-m)
                if delta in (1,13) and min(t+d-t2,d2)>.18:
                    clashes.append((b+1,m,m2,part,part2))
                if delta in range(1,5) and max(m,m2)<55:
                    dense.append((b+1,m,m2))
                if delta==0 and part!=part2 and 'theme' in (part,part2) and abs(t-t2)<.12:
                    doubles.append((b+1,m,part,part2))
        for what,problems in [('outside',misses),('seconds',clashes),('low',dense),('doubled',doubles)]:
            print(what,len(problems),problems[:40])

    def bed(self,b,level,voices=(2,3),dur=None):
        ch=self.staves[self.chart[b]]
        for j,i in enumerate(voices):
            self.note(b,.06*j,'air',ch[i],dur or self.beats-.38,level,'pad',.03)

    def guitar(self,b,pattern,g):
        # Thumb (0,1) and three individual fingers (2,3,4).
        chord=self.staves[self.chart[b]]
        for i,c in enumerate(pattern):
            if c=='.': continue
            k=int(c)
            bass=k<2
            d=min(self.beats-i/2-.05,1.56 if bass else 1.32)
            weight = (1 if i==0 else .83) if bass else (.77 if k==4 else .66)
            self.note(b,i/2,'thumb' if bass else 'pick',chord[k],d,g*weight,
                      'bass' if bass else 'inner',.008 if not bass else 0)


# Mix positions, recorded strike, amplitude, pan, damping, tone, attack.
# Compensation across samples is deliberately partial to retain each string's character.
CHAIRS = {
 'mandolin': ('guitar',.59,1.04,.16,.24,1.,.001),
 'surf': ('guitar',.67,1.02,.12,.26,1.,.002),
 'tine': ('electric',.45,.66,-.12,.39,1,0),
 'thumb': ('guitar',.47,1.35,-.12,.30,.91,.002),
 'pick':  ('guitar',.38,1.13,-.24,.33,.97,.002),
 'nylon': ('guitar',.50,1.16, .13,.43,.97,.002),
 'glass': ('guitar',.36,1.15,-.18,.93,.81,.009),
 'uke':   ('ukulele',.55,1.24,.19,.28,.92,.002),
 'chop':  ('ukulele',.31, .66,.30,.14,.83,.003),
 'ivory': ('piano',.40,1.21, .08,.59,.88,.003),
 'felt':  ('piano',.29,1.48, .07,.92,.68,.013),
 'left':  ('piano',.32, .82,-.13,.64,.80,.007),
 'shell': ('piano',.37, .86,-.18,.32,.84,.003),
 'air':   ('organ',.31, .76, .02,.91,.43,.72),
 'bow':   ('vibes',.41,1.55, .23,1.18,.60,.53),
 'bell':  ('glock',.35,1.76,-.18,.64,.68,.004),
 'wood':  ('mallet',.45,1.00,-.04,.34,1,0),
 'plunk': ('bass',.44,1.00, .00,.19,1,0),
}
DRUMS = {
 'l':('cajon/Cajon_hit3_p_', .43,.01),
 's':('cajon/Cajon_hit1_mp_',.39,.10),
 't':('cajon/Cajon_hit2_pp_',.62,.12),
 'x':('shaker/Mid_ShakerLowFaster_Down_',1.45,.32),
 'o':('shaker/Mid_ShakerLowFaster_Up_',.93,.35)
}


def struck(m,d,rel,bass=False):
    # A hollow wood attack with a tuned fourth partial melting into a soft
    # ringing bar. The bass instead has a short pitch scoop and string buzz.
    t=np.arange(round((d+rel)*SR))/SR
    f=440*2**((m-69)/12)
    if bass:
        a=2*np.pi*f*(t+.00048*(1-np.exp(-t/.029)))
        y=((.65 if f<80 else 1.)*np.sin(a)+.51*np.sin(2.001*a)*np.exp(-t/.39)+.19*np.sin(3.005*a)*np.exp(-t/.25)
           +.075*np.sin(5.01*a)*np.exp(-t/.08))*.117*np.exp(-t/.68)
    else:
        a=2*np.pi*f*t
        y=(np.sin(a)+.23*np.sin(3.997*a)*np.exp(-t/.104)+.063*np.sin(9.34*a)*np.exp(-t/.021)
           +.12*np.sin(1.002*a))*.113*np.exp(-t/(.96*440/f)**.55)
        y*=.95+.05*np.cos(2*np.pi*4.4*t)
    y*=np.minimum(1,t/(.009 if bass else .004))*np.cos(np.maximum(0,t-d)*np.pi/(2*rel))**2
    return np.stack((y,y),axis=1)


def play(s):
    q=60/s.bpm
    bars=len(s.chart)
    n=round(bars*s.beats*q*SR)
    p=M.Part(n/SR+4)
    rng=np.random.default_rng(s.seed)
    # The whole ensemble leans through a four-bar phrase together. Keep
    # bar one at the loop point, with a small intake of breath beforehand.
    def clock(t):
        x=t/s.beats
        return (t+(s.swing-.5)*(1-abs(2*(t%1)-1)))*q + .031*np.sin(np.pi*x/2)+.011*np.sin(np.pi*x)
    comp={}
    previous=None
    for t,v,m,d,g,part,delay in s.events:
        ins,vel,amp,pan,rel,bright,att=CHAIRS[v]
        start=clock(t)
        dur=clock(t+d)-start
        lead=part in ('theme','reply')
        at=start+delay+rng.normal(.009 if lead else 0,.009 if lead else .005)
        if lead:
            at+=.013*np.sin(2.3*t/s.beats)
            dur*=.90 if d>=1 else .80
            if d<=.5: rel*=.60
            # Give the second note of a repeated pair a lighter touch.
            bar=int(t//s.beats)
            g*=1+.055*np.sin(np.pi*((bar%8)-1)/4)
            if part=='theme' and previous and previous[0]==m and t-previous[1]<=1:
                dur*=.79
                g*=.89
            if part=='theme': previous=(m,t)
        g*=rng.uniform(.94,1.055)
        if ins=='electric':
            # Soft struck tine. The attack brightens and dies before the body.
            t=np.arange(round((dur+rel)*SR))/SR
            phase=2*np.pi*440*2**((m-69)/12)*t
            y=.115*(np.sin(phase+.51*np.sin(2*phase)*np.exp(-6*t))+.18*np.sin(2.006*phase))
            y*=np.minimum(1,t/.008)*np.exp(-t*1.65)*np.cos(np.maximum(0,t-dur)*np.pi/(2*rel))**2
            y=np.stack((y,y*(.94+.06*np.sin(2*np.pi*3.2*t))),axis=1)
        elif ins in ('bass','mallet'):
            y=struck(m,dur,rel,ins=='bass')
        else:
            inst=M.inst(ins)
            if (v,m) not in comp:
                a=inst.note(m,vel,3 if v=='bow' else 1.3,attack=att,release=.2)
                ref={'organ':-38,'glock':-46,'vibes':-36,'piano':-33,'ukulele':-35}.get(ins,-32)
                diff=ref-10*np.log10(np.mean(a*a)+1e-12)
                trim=np.clip(diff*.83,-10,8) if v=='bow' else np.clip(diff*.62,-7,7)
                comp[v,m]=10**(trim/20)
            amp*=comp[v,m]
            strike=vel*np.clip(1+.29*(g-1),.78,1.12)
            if v=='bell': strike=min(.387,strike)
            y=inst.note(m,strike,dur,attack=min(att,dur*.61),release=rel,bright=bright)
            if v=='mandolin':
                # Paired strings just apart in pitch, picked in succession.
                twin=signal.resample_poly(y,499,500,axis=0)
                shift=round(SR*.009)
                y=S.highpass(y,270)*.78
                y[shift:]+=S.highpass(twin[:len(y)-shift],285)*.55
            if v=='surf':
                # A tremolo amp and a short, dark slapback.
                t=np.arange(len(y))/SR
                y=.125*np.tanh(y*10)*(.88+.12*np.sin(2*np.pi*4.8*t[:,None]))
                shift=round(SR*.137)
                y=np.pad(y,((0,shift),(0,0)))
                y[shift:]+=.27*S.lowpass(y[:-shift,::-1],2600)
            if v=='bow': y=S.lowpass(y,1120,order=3)
            if v=='glass': y=S.highpass(y,330*2**((m-69)/12))
        if v=='left' and part=='bass':
            amp*=s.piano_bass
            # Add body to the upright at low velocity, quietly following
            # the lowest notes with a soft plucked string.
            if m<=53 and t%s.beats==0:
                bottom=struck(m,dur,.20,True)
                S.place(p.buf,bottom,at%(n/SR),0,.37*g)
        S.place(p.buf,y,at%(n/SR),pan,amp*g)
    for t,c,g in s.hits:
        name,gain,pan=DRUMS[c]
        pool=M.perc('vcsl/'+name+'*.wav')
        y=pool[rng.integers(len(pool))]
        S.place(p.buf,y,(clock(t)+rng.normal(.009 if c=='s' else 0,.005))%(n/SR),
                pan,g*gain*rng.uniform(.91,1.06))
    # Wrap dry releases. Warm the room send and IIR filters up with the
    # preceding audio as well, so their states are periodic across the join.
    x=fold_loop(p.buf,n)
    del p
    t60,wet=s.room
    pre=round(SR*(1.3*t60+.3))
    x=S.room(np.concatenate([x[-pre:],x]),s.seed+100,t60,wet)
    for frequency,db in s.shelves:
        x=signal.sosfilt(S._shelf(frequency,db),x,axis=0)
    x=S.warm(x,shelf_db=-4.5)[pre:].copy()
    x-=x.mean(axis=0)
    x*=10**((s.target-S.lufs(x))/20)
    if np.max(abs(x))>10**(-3.6/20):
        border=SR//5
        x*=S.limit_gain(np.pad(x,((border,border),(0,0)),mode='wrap'),-3.6)[border:-border,None]
    return x


def trail_a():
    """D major, 4/4. Intro, A A' B, caesura, C B' A'', plagal tag."""
    s=Song("The Long Way to TR",221,84)
    s.staves={
        'D':(50,45,57,62,66), 'D/f':(42,50,57,62,66), 'A/c':(49,45,57,61,64),
        'A':(45,52,57,61,64), 'Bm':(47,54,57,62,66), 'Bm/a':(45,54,59,62,66),
        'G':(43,50,59,62,67), 'Em':(40,47,55,59,64),'Em3':(52,47,55,59,64), 'As':(45,52,55,62,64),
        'G/b':(47,50,59,62,67), 'D/a':(45,50,57,62,66), 'F#m':(42,49,57,61,66),
        'E/g':(44,52,59,62,64), 'Gm':(43,50,58,62,67)
    }
    verse='D A/c Bm G D/f Em A D'
    # A pair of short calls, the second climbing a third further.
    s.section('D G D/f A','..a-.h-a b---..g- h---.... ....e-ha','nylon',.77)
    s.section(verse,'''
        a-.D-H-E I---.a-I D-D.H-ED b----.ga
        a-.D-H-A G-E-.b-g a-I-E-I- D----...
    ''','uke')
    s.write(5,'....e... ........ ...d-g..','ivory',.56)
    s.write(11,'....dha-','bell',.56,12)
    s.section('D A/c Bm Bm/a G D/f Em A','''
        a-.D-H-E I--E.a-I D-.H-A-H D---..ED
        b-D-.b-a h---.e-d g-.b-g-e e---..ha
    ''',['nylon']*4+['uke']*4,.97)
    s.write(12,'....H-.. ........ D---.... ........ ....D---','bell',.50,12)
    middle='G D/f Em Bm G D/a E/g A'
    s.section(middle,'''
        G---H-ED H----.a- b-D-E--D H---.... 
        .b-D-G-A H-D-.a-h b---h-j- a---....
    ''','ivory',.95)
    s.write(23,'....h-a- b---.... ........ ........ ....e-a-','nylon',.75)
    s.section('D G D/f As','a------- ........ h---.... e-----..','bow',.93)
    s.section('Bm F#m G D/f Em Bm G A','''
        ..h-b-D- I---..ha b--a.g-d h----...
        ..e-g-b- D---.a-h g-b-D--b a---..EI
    ''','nylon',.89)
    s.write(33,'....E--- ........ ....D--a ........ ....H---','felt',.56)
    s.section(middle,'''
        G---H-ED H----... .g-b-E-G H---D-H-
        G-A-B--A H-D-..ha b-D-E--D I----.ha
    ''',['uke']*4+['ivory']*4,1.01)
    s.write(41,'....a-h- ........ ........ G---....','bell',.54,12)
    s.section(verse,'''
        a-.D-H-E I---.a-I D-D.H-ED b---..ga
        a-.D-H-A G-E-.b-g a-I-E-HI D-----..
    ''','uke',1.04)
    s.write(48,'a--D-H-- I---.... D---H--- b---.... ....H-A- G-E-.... ....E--- D---....','bell',.64,12)
    s.section('G D/f Em Bm G Gm D/a A','''
        .b-D-G-- H-D-.a-h g--b.a-g h---....
        b---.a-g u---..g- h-----.. e---....
    ''','nylon',.82)
    patterns=['02341.32','0.34123.','02.413.2','0.34..2.','03.21.43','0.2.13.2','023.1432','0.3.1...']
    for b in range(len(s.chart)):
        i=(b-4)%8
        level=.90+.08*np.sin(i*np.pi/7)
        sparse=b<4 or 28<=b<36 or b>=60
        if sparse:
            level=.78
        if b not in (29,30):
            pattern=['0..3.2..','0.2.1...','0..41.3.','0.32....'][b%4] if sparse else patterns[(i+(2 if 12<=b<20 else 0))%8]
            s.guitar(b,pattern,level)
        s.bed(b,1.1 if sparse else .75,(2,3,4) if sparse else (3,4))
        if 4<=b<28 or 36<=b<60:
            intensity=.95 if 12<=b<24 or 44<=b<56 else .71
            s.rhythm(b,['l.s.l.s.','l.st..s.','l.s.l.st','l.s...t.'][i%4],intensity)
            s.rhythm(b,'xoxoxoxo' if i%4!=3 else 'x.xox...',intensity)
        if 12<=b<16 or 20<=b<27 or 44<=b<55:
            ch=s.staves[s.chart[b]]
            for t in ([1,2.5,3] if i%2==0 else [1,3]):
                for k,m in enumerate(ch[2:4]):
                    s.note(b,t,'chop',m+12 if m<60 else m,.29,.76 if t!=2.5 else .54,'strum',k*.013)
    return s


def render(name, song):
    path=HERE/(name+'.ogg')
    x=play(song)
    for _ in range(3):
        subprocess.run(['ffmpeg','-y','-loglevel','error','-filter_threads','1','-f','f32le',
            '-ar',str(SR),'-ac','2','-i','-','-c:a','libvorbis','-flags:a','+bitexact',
            '-fflags','+bitexact','-threads','1','-q:a',str(song.quality),str(path)],
            input=x.astype('<f4').tobytes(),check=True)
        y=decode(path).astype(float)
        assert len(x)==len(y),(len(x),len(y))
        loud=S.lufs(y)
        if abs(loud-song.target)<.046: break
        x*=10**((song.target-loud)/20)
    assert round(loud,1)==song.target
    peak=max(S.true_peak_db(y[max(0,i-128):i+SR*12+128]) for i in range(0,len(y),SR*12))
    assert peak < -2
    meta=dict(title=song.title,secs=round(len(x)/SR,3),bars=len(song.chart)*song.beats//4,
              bpm=song.bpm,lufs=round(loud,1),tp=round(peak,1),kb=path.stat().st_size//1024)
    print(name,meta,flush=True)
    measure(path)
    return meta


def trail_b():
    """F major, 6/8. The 96 bars at dotted quarter 64 occupy 72 four-beat bars."""
    s=Song("Blue Heron Bend",222,96,3,room=(1.93,.30),quality=2.8)
    s.staves={
        'F':(41,48,57,60,65), 'F3':(53,48,57,60,65), 'F/a':(45,48,57,60,65),'F/c':(48,53,57,60,65),
        'C':(48,43,55,60,64),'C/e':(52,48,55,60,64),'C7':(48,43,58,60,64),
        'Cs':(48,43,58,60,65), 'Dm':(50,45,57,60,65),'Dm/c':(48,50,57,62,65),
        'Bb':(46,53,58,62,65), 'Bb/d':(50,53,58,62,65),'Bb/c':(48,53,58,62,65),
        'Gm':(43,50,58,62,65),'Am':(45,52,57,60,64), 'Am/c':(48,52,57,60,64),
        'A7':(45,52,55,61,64),'G/b':(47,50,55,62,67),'Eb':(51,46,55,58,63),
        'Bbm':(46,53,58,61,65)
    }
    s.section('F Bb F/a C F Bb Gm C','''
        ...... ..f-a- g--f-- e----- ...... ..f-d- ...... ...ceg
    ''','glass',.83)
    verse='F3 C/e Dm Dm/c Bb F/a Gm C F Am Bb G/b F/c Cs C7 F'
    head='''
        a----g e--c-- d-f-a- C--a.. u--a-g f--c-- d----- ...ceg
        a----C E--C-a D-D-F- G---.. F--C-a u--a-g e--g-e f-----
    '''
    s.section(verse,head,'nylon')
    s.write(10,'...... ...fc. ...... ...... ...uag e-----','felt',.56,12)
    s.section('F3 C/e Dm Am/c Bb F/a Gm C Dm Am Bb G/b F/c Cs C7 F','''
        a----g e-c-g- f-a-D- E--C.. D--C-u a--f-- g----- ...ega
        D----C a--g-e f--d-f g--d-- a-C-F- D--u-g e-g-C- a-----
    ''','ivory',.95)
    s.write(26,'...... ...a-g f--d-- ...... ...d-- c-----','nylon',.55)
    s.section('Bb Am Gm F/a Bb C Dm Dm/c Gm Am Bb Am Gm C A7 Dm','''
        f--d-- e--c-- d--u-- a----- ..f-u- ..g-C- ..a-D- f-----
        g--a-u C--D-E F--D-u C---.. u--g-d e--g-e i--e-a d-----
    ''',['uke']*8+['nylon']*8,.91)
    s.write(40,'D----- C----- u----- ...... ...... ...... ...... a-----','bow',1.0)
    s.section('Eb Bb/d F/c Bb/c Eb Bb/d Gm C','''
        g----- f----- a----- ...... u----- d----- f----- e-----
    ''','bow',1.22)
    s.write(57,'...f-d c----- ...du. ...... ...f-d ...... ...cde','glass',.72)
    s.section('Dm Am/c Bb F/a Gm F/a Bb/c C','''
        f-a-D- C--a-- u-d-f- a----- .g.f.d .f.a.C D---.. ...ceg
    ''','nylon',.91)
    s.section(verse,'''
        a----g e--c-- d-f-a- C--a.. u--a-g f--c-- d---.f g--ceg
        a--g-C E--C-a D-D-F- G--D-- F--C-a u--a-g e--g-e f-----
    ''',['nylon']*8+['ivory']*8,1.0)
    s.write(72,'C----- ...... ...f-a ...... D----- C----- ...... ......','felt',.55)
    s.write(82,'...D-- ...... ...C-- ...... ...... ...a-g','bell',.44,12)
    s.section('Bb F/a Gm F/c Bb Bbm F C','''
        f--d-- c----- ..d-f- a--f-- d----- r----- c----- ......
    ''','glass',.79)
    for b,name in enumerate(s.chart):
        ch=s.staves[name]
        i=b%8
        floaty=b<8 or 56<=b<64 or b>=88
        if 24<=b<40 or 64<=b<72 or 80<=b<88:
            s.guitar(b,['024.3.','0.312.','023143','0..43.','02.13.','034.2.','0.3123','0.3...'][i],.79)
        else:
            # Rock from the left hand to the right, occasionally sustain
            # a full bar underneath a three-against-two reply.
            s.note(b,0,'left',ch[0],2.65,.84 if floaty else 1,'bass')
            if not (56<=b<64):
                for j,k in enumerate(['..23..','.2.43.','.23.4.','...32.','..324.','.234..','..2.3.','...4..'][i]):
                    if k!='.':
                        s.note(b,j/2,'left',ch[int(k)],min(1.35,2.95-j/2),.62)
        s.bed(b,1.0 if floaty else .74,(2,3,4) if floaty else (2,3))
        if 16<=b<55 or 68<=b<87:
            s.rhythm(b,'l..t..' if i!=7 else 'l.....',.58)
            s.rhythm(b,'x.oxo.' if i%2==0 else 'x.ox..',.58)
    return s


def winter():
    """E minor, 4/4. G major opens out into a chromatic inner line E, Eb, D, D#."""
    s=Song("Mittens on the Radiator",223,72,target=-21.5,room=(2.19,.32),quality=3)
    s.staves={
        'Em':(40,47,55,59,64),'Em3':(52,47,55,59,64),'Em/d':(50,47,55,59,64),'Em/d2':(38,47,55,59,64),'Em/b':(47,52,55,59,64),
        'C':(48,43,55,60,64),'C/e':(52,48,55,60,64),'G':(43,50,55,59,62),
        'G/b':(47,50,55,59,62),'G/d':(50,47,55,59,62),
        'D':(50,45,57,62,66),'D/f':(42,50,57,62,66),'Ds':(50,45,57,62,67),
        'Am':(45,52,55,60,64), 'B7':(47,54,57,59,63),'Bm':(47,54,57,59,62),
        'A/c':(49,45,57,61,64),'Cm':(48,43,55,60,63),'A':(45,52,57,61,64),
        'C/d':(50,45,55,60,64)
    }
    a='Em3 Em/d C G/b Am Em/b B7 Em'
    s.section('C G/b Am B7','..e--g-b d----... ...c-e-g h-----..','glass',.77)
    s.section(a,'''
        .h-b---g h-e-d--- e--g..a- b-----..
        .e-a---g e-d-b--- a--h.k-h e-----..
    ''','felt',1.04)
    s.write(7,'....d-g- ........ ........ ....h---','bell',.61,12)
    s.section('Em D/f G G/b C G/b Am D','''
        .h-b---g h-e-d--h g---.a-b D----..b
        C---b-ag d---..g- e-g-a--C a-----..
    ''','glass',1.06)
    s.write(13,'....a--- b----... ....g--- ........ ....d---','bow',1.03)
    s.section('G Bm C D G/d A/c C/d D','''
        D--b..a- h--a..b- C-E-D--C a---....
        D--G.H-D E--I..a- g---..e- h-----..
    ''','ivory',.93)
    s.write(23,'....d-h- g---.... ....e---','nylon',.62)
    s.section('C Cm G/b B7','e------- k------- d------- k-------','bow',1.34)
    s.write(28,'..g-.C.. ..g-.C.. ..g-.b.. ..h-.b..','bell',.68,12)
    s.section('Em Bm C G/b Am Em/b C B7','''
        b----.a- h----.d- e----.g- b--d....
        c---.d-e g--b..g- e--g..e- k-----..
    ''','nylon',.83)
    s.write(32,'....g--- ....h--- ....e--- ....d--- ........ ........ ....g--- ....h---','felt',.67,12)
    s.section(a,'''
        .h-b---g h-e-d--- e--g..a- b----.g-
        .e-a---g e-d-b--a h--a.k-h e-----..
    ''','felt',1.07)
    s.write(40,'.h-b---- ........ e--g.... b----... ...a---- ....b--- h---.... e----...','bell',.68,12)
    s.section('C G/b Am D G D/f Em Em/d2','''
        g--e..d- d---..b- a---g-e- h---....
        .d-g---a h-e-d--- e-----.. ........
    ''','glass',.82)
    for b,name in enumerate(s.chart):
        ch=s.staves[name]
        i=b%8
        thin=28<=b<32 or b>=52 or b<4
        if 12<=b<20 or 32<=b<40 or 48<=b<52:
            s.guitar(b,['0.3..42.','0..2.3..','0.2.13..','0..34...'][b%4],.73)
        else:
            # The bottom octave and the answer on the back half of beat
            # two are one gesture. Rest the right hand under each long B.
            s.note(b,0,'left',ch[0],2.47 if name in ('Em/d','G/d') else 3.44,1.07 if not thin else .83,'bass')
            if not thin:
                if i%4!=3:
                    s.note(b,1.5,'left',ch[2],1.87,.71)
                    s.note(b,1.5,'left',ch[3],1.94,.67,'inner',.026)
                if i in (0,2,4,5):
                    s.note(b,2.75,'left',ch[1],.89,.76,'bass')
                if 20<=b<28:
                    s.note(b,.5,'glass',ch[4],1.2,.54)
        s.bed(b,1.1 if thin else .86,(2,3,4) if thin or b%4==3 else (2,3))
        if b in (4,8,19,21,26,35,37,40,44,50,54):
            s.note(b,.35,'bow',ch[4]+12,2.98,.57,'halo')
    return s


def quiet():
    """A major, 4/4. The fifth becomes a ninth over D. Return an octave higher."""
    s=Song("Where the Water Slows",224,60,target=-24.5,room=(3.28,.39),quality=4,
           shelves=((210,-2.5),(610,-4.5)),piano_bass=1.76)
    s.staves={
        'A':(45,52,57,61,64),'A/c':(49,52,57,61,64),'A/e':(40,52,57,61,64),
        'D':(50,45,57,62,66),'D/a':(45,50,57,62,66),'D/f':(42,50,57,62,66),
        'Bm':(47,54,57,62,66),'Bm/e':(40,47,57,62,66),
        'F#m':(42,49,57,61,66),'F#m/e':(40,49,57,61,66),
        'E':(40,47,56,59,64),'E/g':(44,47,56,59,64),
        'C#m':(49,44,56,61,64),'G':(43,50,55,59,62),
        'E5':(40,47,52,59,64),'Es':(40,47,57,59,64)
    }
    s.section('D/a A D/a A','....e--- ........ ....h--- e-------','glass',.80,12)
    a='A E5 F#m F#m/e D A/c Bm Es'
    s.section(a,'''
        ..e--b-- a---j--- h------- ........
        ..d--a-- e------i d-----.. ........
    ''','felt',.88)
    s.write(7,'...i--e- h-----.. ........ ....h--- ..e---b-','glass',.66)
    s.section('D A/c Bm A G D/f Bm/e E','''
        a-----.. ..e--i-- d--e-h-- e-------
        ..d--b-- a---h--- e-----.. ........
    ''','nylon',.84)
    s.write(12,'h------- e------- ........ ........ g------- h------- ........ ....e---','bow',1.04,12)
    s.section('F#m C#m D A/e Bm A/c D Es','''
        ..i--h-- j---b--- a----.h- e-----..
        ..h--D-- I---b-a- h-----.. ........
    ''','felt',.92)
    s.write(23,'....e--- d------- e------- ..a----- b-----..','glass',.62,12)
    s.section('D/a A D/a A','h------- e------- ........ ........','bow',1.0,12)
    s.write(30,'.....d-- i-------','glass',.72)
    s.section(a,'''
        ..e--b-- a---j--- h----.i- e-----..
        ..d--a-- e-----i- d---h--- e-------
    ''','felt',.86,12)
    s.write(34,'....h--- i-----.. ........ ........ ....d--- ..b---a-','nylon',.54)
    s.section('D A/c Bm/e Es','..a--h-- e-----.. d-----.. ........','glass',.76)
    # Pedals and shared inner pitches continue across changes. Let each
    # flue pipe have one swell through a cadence, rather than re-keying it.
    for k in (2,3,4):
        b=0
        while b<len(s.chart):
            m=s.staves[s.chart[b]][k]
            end=b+1
            while end<len(s.chart) and end-b<3 and s.staves[s.chart[end]][k]==m:
                end+=1
            s.note(b,.12*(k-2),'air',m,(end-b)*4-.55,.84 if k==4 else .96,'pad')
            b=end
    for b,name in enumerate(s.chart):
        ch=s.staves[name]
        if b not in (2,7,11,15,19,27,30,31,35,43):
            s.note(b,0,'left',ch[0],3.4,.77 if b%4==0 else .64,'bass')
        if b in (0,3,6,10,16,20,23,24,32,36,40):
            s.note(b,.86,'left',ch[1],2.55,.50,'bass')
        if b in (1,8,14,21,26,33,38,42):
            s.note(b,1.35,'bow',ch[3]+12,2.10,.62,'halo')
    return s


def downtown():
    """Bb major, 4/4. A swung sixth, a falling third and a two-note shop bell."""
    s=Song("Open at Nine",225,82,swing=.594,room=(1.26,.22),quality=2.5)
    # Upright piano shells. Keep the two inside voices close through
    # the turnarounds, leaving the third or sixth for the tune to supply.
    s.staves={
        'Bb':(34,41,53,58,62), 'Bb6':(34,41,55,58,62), 'Bb/d':(38,41,53,58,62),
        'Bb/f':(41,46,55,58,62), 'Bb7':(34,41,56,58,62), 'Gm':(43,38,53,58,62),
        'G7':(43,38,53,59,62),'Cm':(36,43,55,58,63),'Cm/e':(39,43,55,58,63),
        'Dm':(38,45,53,57,60), 'F':(41,36,53,57,63), 'Fs':(41,36,55,58,63),
        'Eb':(39,46,55,58,62),'Ebm':(39,46,54,58,60),'F/a':(33,41,53,57,63),
        'Am7b5':(33,39,55,60,63),'D7':(38,45,54,60,62),'Gm/f':(41,43,55,58,62),
        'Fm':(41,36,56,60,63),'C7':(36,43,55,58,64),'Eb/f':(41,39,55,58,63)
    }
    head='Bb6 Gm Cm F Dm G7 Cm F'
    door='''
        .f.D-D-C u--g.... .v.C-C-u a--f....
    '''
    s.section('Bb6 Bb/d Cm F','u--f.g-. u---.... ...g.u-. a---....','wood',.71)
    s.write(1,'....d-f- ........ ...vc...','uke',.68)
    s.section(head,door+'''
        .f.a-C-D b--g.d-f g-.u-v-g a---....
    ''','wood',.79)
    s.write(5,'....d.f. ........ ....c.v. ........ ........ ........ ....v-c.','uke',.78)
    s.section('Bb6 Gm Cm F Bb/d Eb Ebm Bb','''
        .f.D-D-C u--g...f g-u-C-V- a---....
        .d.f-u-a g--u-D-u z--v.c-v d---....
    ''','uke',1.08)
    s.write(13,'....D-C- ........ ....a-f. ........ ........ ........ ....f--a','wood',.56)
    bridge='Eb Bb/d Cm Bb6 Am7b5 D7 Gm Gm/f'
    s.section(bridge,'''
        u--g-D-- C-u-f--- g--v-u-- a-g-d---
        .c-v-g-C a--z-d-- g---.a-u D----...
    ''','wood',.80)
    s.write(21,'....d-f- ........ ....u-f- ........ ........ ....d--- ....f-g.','ivory',.57)
    s.section('Eb Ebm Bb/f F','g----... z----... f----... v---....','uke',.83)
    s.write(28,'...u-D-- ...u-C-- ...u-g-- ...a-f--','wood',.54)
    s.section('Bb6 F/a Gm Gm/f Eb Bb/d C7 F','''
        ..d-f-g- a--f.... ..d-f-g- u---....
        .v-g-u-D C--u.a-f e-g-u-C- a---....
    ''','ivory',.97)
    s.write(33,'....f.a. ........ ....u.D. ........ ........ ........ ....c-v.','uke',.74)
    s.section('Eb Bb/d Cm Bb7 Fm Bb7 Eb Ebm','''
        u--g-D-- C-u-f--- g--v-u-- w-f-d---
        .w.C-V-F D--u.w-f g--u-D-- C---..uz
    ''',['uke']*4+['wood']*4,.86)
    s.write(43,'....f-w- ........ ....d-f- ........ ....v...','ivory',.58)
    s.section(head,door+'''
        .f.a-C-D b--g.d-f g-.u-C-V a---..cf
    ''','wood',.83)
    s.write(49,'....d.f. ........ ....c.v. ........ ....b... ........ ....a-f.','uke',.77)
    s.section('Bb6 Bb7 Eb Ebm Bb/f Gm Cm F','''
        u---.f-g w--f.... g---.u-D C---....
        .f.D-D-C u--g.... .v.C-C-u a---.c-f
    ''',['ivory']*4+['wood']*4,.74)
    s.write(57,'....d--f ........ ....z--v ........ ....d-f.','uke',.65)
    # The hinge in the head is two short repeated knocks. The second
    # gets a tiny lower neighbour on the last pass.
    for b,m in ((48,72),(50,70),(60,72)):
        s.note(b,2.40,'wood',m,.12,.32,'grace')
    for b,name in enumerate(s.chart):
        ch=s.staves[name]
        i=b%8
        light=b<4 or 28<=b<36 or b>=60
        walking=20<=b<28 or 40<=b<48
        # A player moving into the next bass note, with longer notes
        # where the tune takes a breath. Avoid leaping out of the pocket.
        line=[(0,ch[0],.84 if walking else 1.63)]
        if walking:
            line.extend([(1,ch[1],.72),(2,ch[0],.86)])
        elif not light:
            line.append((2.5 if i in (1,2,5) else 2,ch[1],.72 if i%2 else .94))
        if (walking or i in (3,7)) and not light:
            dest=s.staves[s.chart[(b+1)%len(s.chart)]][0]
            approach=dest+1 if dest<ch[0] else dest-1
            if name=='Cm' and dest==34: approach=36
            line.append((3.5 if not walking else 3,approach,.37 if not walking else .74))
        for t,m,d in line:
            s.note(b,t,'plunk',m,d,1.09 if t==0 else .78,'bass')
        if light:
            hits=[(.5,1.2,.86),(2.5,.48,.68)] if b%2==0 else [(0,2.24,.77)]
        elif walking:
            hits=[(1,.58,.91),(2.5,.81,.74)] if b%2==0 else [(.5,.60,.78),(2,1.38,.86)]
        elif i in (1,3,7):
            hits=[(.5,.8,.90),(2,.51,.79),(3,.42,.70)]
        else:
            hits=[(0,1.18,.88),(1.5,.65,.84),(3,.38,.74)]
        if b in (3,35,63):
            # Hold the last two beats under the pickup to the head.
            hits.append((2.25,1.78,.54))
        for t,d,g in hits:
            for j,m in enumerate(ch[2:]):
                if (j==0 and d<.55) or (b==36 and j==2 and t==0): continue
                s.note(b,t,'shell',m,d,g,'comp',.009*j)
        if 4<=b<28 or 32<=b<60:
            s.rhythm(b,['l.s..lt.','l.t.l.s.','l.s.l.t.','l.t...s.'][b%4],.68 if walking else .84)
            s.rhythm(b,'x.oxx.o.' if walking else ('xoxoxoxo' if i%4!=3 else 'x.xox...'),.86)
        elif b in (2,3,30,31,60,61):
            s.rhythm(b,'..o...o.',.63)
    return s


SONGS = dict(trail_a=trail_a,trail_b=trail_b,winter=winter,quiet=quiet,downtown=downtown)


def make(name):
    return render(name, SONGS[name]())


def main(args):
    if args==['--audit']:
        for score in SONGS.values():
            score().audit()
        return
    if args==['--measure']:
        folder=ROOT/'game/assets/v2/audio/music_b40'
        for name in ('porch_day','porch_soft','keys_day','keys_soft'):
            measure(folder/(name+'.ogg'))
        for name in SONGS:
            measure(HERE/(name+'.ogg'))
        return
    from concurrent.futures import ProcessPoolExecutor
    names=args or list(SONGS)
    if set(names)-SONGS.keys():
        raise SystemExit('Choose tracks from '+', '.join(SONGS))
    path=HERE/'manifest.json'
    data=json.loads(path.read_text()) if path.exists() and args else {}
    with ProcessPoolExecutor(max_workers=min(5,len(names))) as pool:
        data.update(zip(names,pool.map(make,names)))
    path.write_text(json.dumps({k:data[k] for k in SONGS if k in data},indent=1)+'\n')


if __name__=='__main__':
    main(sys.argv[1:])

