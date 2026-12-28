#!/usr/bin/env python3
"""The Greenville sessions. Render with python3 tools/audio/river_band.py --write.
Uses the existing CC0 sample library and offline mixer. No recorded songs are inputs.
Two eighth-note phrases per line, degrees 1-7 and 8/9 above. Dash sustains, dot rests.
"""
import hashlib
import json
import sys
from concurrent.futures import ProcessPoolExecutor


import music_astra as band
from porch_records import RECORDS
import numpy as np
from scipy import signal
from build_party_b78 import drum
from build_party_b88 import encode

sys.path.insert(0, str(band.ROOT / 'tools'))
import srs_write_gate

ROOT = band.ROOT / 'game/assets/v2/audio'
# Title, tempo, tonic, scale, featured player, harmony, call and answer, middle eight.
RIDES = {
    'porch_day': ('Two Mugs on the Steps', 82, 62, 'major', 'mandolin', '16413254',
                  '3--.52-1 6---..13 4-6.5-3. 2---....', '6..587-5 3--21... 2-.45-32 1-----..'),
    'porch_soft': ('The Last Porch Light', 65, 60, 'major', 'glass', '41362541',
                   '..6-5--- 3--.2-1. ..5-3--2 1-----..', '4---..62 5--2.... 6-5.4--- 3----...'),
    'keys_day': ('Saturday Paper', 91, 58, 'major', 'tine', '25116345',
                 '.4-62..3 5-2..7-5 3-.51--- ...3.21.', '8-6..53. 7--.35-2 4-.6.85. 2----...'),
    'keys_soft': ('Rain at the Rialto', 70, 60, 'dorian', 'tine', '14736145',
                  '1----.3- .6---5.. 4-2--.4. 5----...', '.3--1.6- 5---..53 4-1..6-- 2-----..'),
    'trail_a': ('Past the Mill', 88, 61, 'major', 'nylon', '13564125',
                '5-.3.2-3 7-..5-3. 2---..72 1-.3.56-', '4.6--.84 3--21... 62--..42 5-----..'),
    'trail_b': ('Sunday Spokes', 78, 59, 'mix', 'uke', '17416541',
                '..3.5--6 7--4..2- 4.1---6. 5---....', '6--.81-3 2-.52... 6--4.2-1 1----...'),
    'winter': ('Wool and Woodsmoke', 73, 63, 'major', 'felt', '64153251',
               '..1-6--- 4--6.84- 3----.2. 5-----..', '7---.53. 4--.2--1 ..2-5--7 8-----..'),
    'quiet': ('Under the Heron', 62, 60, 'major', 'bow', '14362541',
              '5-----.. ..4-6--- 3---.... .1------', '..2---4. 5----... 6--.41-- 3-----..'),
    'downtown': ('Trolley Window', 85, 60, 'dorian', 'wood', '14517431',
                 '1.3--.51 6--4..1. 2-.57-2. .3---...', '4--.2-7. 6.4-1... 5.3--.2- 1----...'),
}
PARTY = {
    'trail_dash': ('Chainring Sprint', 138, 62, 'major', 'surf', '14651545',
                   '35-8.6.5 4.6.1--. 6.3-81.3 2---..75', '5.38-..3 2.57.5.. 6-4.18-6 5--..2..'),
    'race': ('Green Lights', 129, 57, 'dorian', 'tine', '17413541',
             '1..35.3- 7.4.2.4- 6-41..64 5-..31..', '3-.575.3 2-.52-.. 4.6.8.64 1--.35..'),
    'bulldog': ('Over the Lip', 144, 58, 'minor', 'surf', '16174351',
                '5-31..35 6.8--.6. 5-.31.53 4--2.7..', '4.6-8..1 3-.57-3. 2..5.72. 1-..1...'),
    'rabbit_rally': ('Bread on the Water', 128, 62, 'mix', 'wood', '11474151',
                     '.5.53-1. .3.36-5. 4-.6..84 7-4.2...', '4.16.4.. 3--.55.3 2.2..57- 1--.1...'),
    'manhunt': ('Firefly Tag', 106, 59, 'minor', 'wood', '13741651',
                '1...5.3. ..7..5.3 2..4.72. 1---..6.', '..3.15.. 6..8.6.3 2..572.. 1---....'),
    'cloud_candy': ('Kick It Back', 118, 60, 'mix', 'surf', '14716541',
                    '3.5..61. 4--.6.81 7..42..4 3-1.5-..', '.6.8.6.3 52..75-2 4..68.46 5---.31.'),
    'alleycat_shuffle': ('Peach Crate Shuffle', 112, 58, 'major', 'tine', '62514125',
                         '..6.81-3 4..62.42 5-2...75 3..51---', '4.6..816 5..35-1. .2.46..4 5---..2.'),
    'boardwalk_bounce': ('Skipping Stones', 104, 60, 'major', 'uke', '41362511',
                         '6..4-1.6 5..3-1.. 3.5..735 6-.3.1..', '2.4-6..2 5..7.2-5 3..21.3. 1---....'),
    'ballpark_soda': ('The Upper Deck', 121, 61, 'dorian', 'mandolin', '14173451',
                      '13.5--.3 6.4.6..8 5-.3.1.. 7-42.4..', '35.73..5 4.18.6.. 2.57-..2 1-..1-..'),
}
SCALES = {'major': (0,2,4,5,7,9,11), 'dorian': (0,2,3,5,7,9,10),
          'minor': (0,2,3,5,7,8,10), 'mix': (0,2,4,5,7,9,10)}
SR = band.SR


def arrange(name):
    if name in RECORDS:
        return RECORDS[name]()
    party = name in PARTY
    index = list(RIDES | PARTY).index(name)
    title, bpm, root, mode, solo, harmony, a, b = (RIDES | PARTY)[name]
    soft = name in ('keys_soft', 'porch_soft', 'quiet', 'winter')
    swing = .59 if name in ('alleycat_shuffle','rabbit_rally','keys_day','downtown') else .52
    s = band.Song(title, 11100 + index, bpm, swing=swing,
                  target=-18 if party else (-24.5 if soft else -20.5),
                  room=(.86,.16) if party else (1.85,.28), quality=2.6)
    def note(degree):
        return root + SCALES[mode][(degree-1)%7] + 12*((degree-1)//7)
    def low(degree, floor):
        return floor + (note(degree)-floor)%12
    chart = [int(c) for c in harmony]
    # Across the bridge move to the relative chord. The final dominant leads back
    # into the opening with a single pickup from the bass.
    middle = [chart[i] for i in (5,4,1,0,6,2,1,7)]
    answer = 'nylon' if solo in ('tine','wood','felt','bow') else 'tine'
    sections = ['head','answer','break','return'] if party else [
        'intro','head','answer','break','duet','return','tail']
    for sec, section in enumerate(sections):
        chords = middle if section == 'break' else chart
        for bar, chord in enumerate(chords):
            i = sec*8 + bar
            s.chart.append(chord)
            quiet = section in ('intro','tail') or (section == 'break' and bar < 4)
            light = quiet or soft
            line = (a+' '+b).split()[bar]
            assert len(line)==8, (name,line)
            lead = answer if section == 'answer' or (section=='duet' and bar%2) else solo
            if section == 'break':
                lead = answer
                line = ('1---..3.', '.5..3-..', '3-5-..1.', '3---....')[bar%4]
            if section in ('intro','tail') and bar%4 not in (1,2):
                line = '........'
            if section=='tail' and bar>=5:
                line='........'
            for j, token in enumerate(line):
                if not token.isdigit(): continue
                degree = int(token) + (chord-1 if section=='break' else 0)
                pitch = note(degree)
                if pitch>77: pitch -= 12
                dur = 1
                while j+dur<8 and line[j+dur]=='-': dur+=1
                if section=='answer' and j>=6 and bar%2: continue
                s.note(i,j/2,lead,pitch,dur*.5,(.72 if quiet else .98)*(.86 if j%2 else 1),'theme')
                if section=='return' and dur>=2 and bar%2==0:
                    s.note(i,j/2,'glass',pitch+12,dur*.45,.32,'reply',.025)
            bass = low(chord,32)
            s.note(i,0,'plunk',bass,1.75 if light else .88,.86,'bass')
            if not quiet:
                s.note(i,2.5 if bar%2 else 2,'plunk',low(chord+4,35),.76,.66,'bass')
            if (party or bar%4==3) and not light:
                nxt = low(chords[(bar+1)%8],32)
                s.note(i,3.5,'plunk',nxt+(-1 if nxt>bass else 1),.38,.55,'bass')
            shell=sorted(low(chord+d,49) for d in (0,2,4))
            if party or name.startswith('keys') or name=='downtown':
                for t in ([.5,2.5] if light else ([.5,1.5,3] if bar%2 else [0,1.5,2.5])):
                    for j,m in enumerate(shell):
                        s.note(i,t,'chop' if party and index%2 else 'tine',m,.42 if party else .78,.44,'comp',.012*j)
            else:
                pick = ('0.2.1.2.', '0..21.2.', '0.12.12.', '02.11.2.')[(bar+index)%4]
                for j,c in enumerate(pick):
                    if c=='.' or (light and j in (1,3,5)): continue
                    s.note(i,j/2,'pick',shell[int(c)],1.1,.58,'comp')
            if not quiet or bar in (5,6):
                s.rhythm(i, ('l..tl.s.', 'l.s..lt.', 'l.t.l.s.', 'l..sl.t.')[index%4] if party else 'l...t...',
                         .79 if party else (.24 if soft else .44))
                s.rhythm(i, 'xox.xxox' if party else '..o...x.', .82 if party else .4)
            if bar in (3,7) and not quiet:
                s.note(i,3.5, 'wood' if party else 'glass',note(chord+2),.32,.41,'reply')
    return s


def render(name):
    song = arrange(name)
    folder = ROOT / ('party' if name in PARTY else 'music_b40')
    path = folder / (name+'.ogg')
    work = band.ROOT / 'build' / 'music' / 'river'
    work.mkdir(parents=True,exist_ok=True)
    band.HERE = work
    if name in PARTY:
        pcm = band.play(song)
        pcm = signal.sosfilt(signal.butter(3,4200,fs=SR,output='sos'),pcm,axis=0)
        meta = encode(work/path.name,pcm,-18,2,True)
        meta.update(title=song.title,bpm=song.bpm,bars=len(song.chart),ch=2,
                    secs=round(len(pcm)/SR,6),tp=meta['true_peak_dbfs'],gain_db=0.,loop=True)
    else:
        meta = band.render(name,song)
    if name in RECORDS:
        meta.update(bars=len(song.chart),beats_per_bar=song.beats)
    data = band.decode(work/path.name)
    jump = float(np.max(abs(data[0]-data[-1])))
    meta.update(loop_seam_dbfs=round(20*np.log10(max(jump,1e-10)),2),
                sha256=hashlib.sha256((work/path.name).read_bytes()).hexdigest(),
                source='River Band, tools/audio/river_band.py',composition_license='Original project composition; samples CC0')
    print(name,song.title,meta['lufs'],meta['tp'],meta['loop_seam_dbfs'],flush=True)
    return meta


def finish(work):
    # One two-bar shaker and brush part fits all nine grooves. Game time
    # sets its tempo from the manifest, leaving the band's tuning alone.
    rng = np.random.default_rng(111)
    pcm = np.zeros((SR*4,2))
    for j in range(32):
        for sound,amp in [('shaker',.64 if j%2==0 else .32),
                          ('brush',.94 if j%8==4 else .22 if j>=28 else 0)]:
            y=drum(sound,rng)
            start=round(j*SR/8)
            pcm[start:start+len(y)] += y[:len(pcm)-start,None]*amp*np.array([.94,1.06])
    pcm = signal.sosfilt(signal.butter(3,4800,fs=SR,output='sos'),pcm,axis=0)
    encode(work/'last_lap.ogg',np.roll(pcm,480,axis=0),-24,2,True,codec_gain_db=.4)


if __name__=='__main__':
    if '--audit' in sys.argv:
        for key in RIDES | PARTY: arrange(key)
        for factory in RECORDS.values(): factory().audit()
        sys.exit(0)
    srs_write_gate.require('River Band score')
    work = band.ROOT / 'build' / 'music' / 'river'
    names = sys.argv[1:] or list(RIDES | PARTY | RECORDS)
    with ProcessPoolExecutor(max_workers=6) as pool:
        results = dict(zip(names,pool.map(render,names)))
    if 'race' in results:
        finish(work)
    for folder,scores in [('music_b40',RIDES | RECORDS),('party',PARTY)]:
        if not results.keys() & scores.keys():
            continue
        dest = ROOT/folder
        manifest=json.loads((dest/'manifest.json').read_text())
        for key in scores:
            if key in results:
                (work/(key+'.ogg')).replace(dest/(key+'.ogg'))
                manifest[key]=results[key]
        if folder=='party' and 'race' in results:
            (work/'last_lap.ogg').replace(dest/'last_lap.ogg')
            for retired in ('bumper','crown_chase','shootout','pixel_picnic'):
                manifest.pop(retired,None)
        (dest/'manifest.json').write_text(json.dumps(manifest,indent=1)+'\n')
