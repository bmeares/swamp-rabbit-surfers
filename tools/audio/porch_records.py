"""Two original cottage records. Eighth-note score and CC0 sample mixer from music_astra.

    python3 tools/audio/river_band.py --write five_flowers river_windows
"""
from music_astra import Song


def thin_voices(song):
    """Leave a pluck out when the soloist already has that pitch, or
    when a passing tone would rub against a long note in the close voicing.
    The lead and walking bass always stay intact.
    """
    players = [e for e in song.events if e[5] in ('theme', 'bass')]
    take = []
    for event in song.events:
        t, _, pitch, length, _, part, _ = event
        if part not in ('theme', 'bass'):
            for start, _, m, duration, _, voice, _ in players:
                overlap = min(t + length, start + duration) - max(t, start)
                gap = abs(m - pitch)
                if gap == 0 and abs(start - t) < .1 and voice == 'theme':
                    break
                if overlap > .16 and (gap in (1,13) or (1 <= gap < 5 and max(pitch,m) < 55)):
                    break
            else:
                take.append(event)
            continue
        take.append(event)
    song.events = take
    return song


def five_flowers():
    """Five Flowers for You, G major. An eighty-bar waltz in ten eight-bar phrases."""
    song = Song("Five Flowers for You", 511370, 96, beats=3, swing=.514,
                room=(1.55, .235), target=-20.5, quality=3.3)
    # Bass, lower string, and a three-note right hand. Inversions keep the
    # little descending bass line moving when the guitar holds a high note.
    song.staves = {
        'G':   (43,50,55,59,62), 'G6': (43,50,55,59,64), 'G/B': (47,50,55,59,62),
        'D/F': (42,50,57,62,66), 'Ds': (38,45,55,60,62), 'D7':  (38,45,54,60,62),
        'Em':  (40,47,55,59,64), 'Em7':(40,47,55,59,62), 'C':   (36,48,55,60,64),
        'C6':  (36,48,57,60,64), 'C/E':(40,48,55,60,64), 'Am':  (45,52,57,60,64),
        'Am7': (45,52,55,60,64), 'Am/C':(48,52,57,60,64),'Bm':  (47,54,59,62,66),
        'B7':  (47,54,57,63,66), 'E7': (40,47,56,59,62), 'A7':  (45,52,55,61,64),
        'Cm':  (36,48,55,60,63), 'G/D':(38,50,55,59,62), 'D':   (38,45,54,57,62),
    }
    home = 'G D/F Em Em7 C G/B Am7 D7'
    turn = 'G Bm C G/B Am7 D7 G G6'
    walk = 'C G/B Am7 Em7 C6 G/B A7 D7'
    verse = 'b--.ag a-h.d- g--beg d---.. e-.gaC b--.gd e---.g h--.da'
    answer = 'b--.ag h-a.b- C--.eg d---.g a-.gCe h-.aed g----- --..gb'
    hill = 'C-.ega b--.de g-e.C- b---.. a-C.eg g--.db a--.gh a---..'
    song.section('G6 G/B C Cm G/D D7 G D7',
                 '...... ....dg e---.. v--.c. d---.g h-..da g---.. ..d-ga', 'glass', .79)
    song.section(home, verse, 'nylon', 1.04)
    song.section(turn, answer, 'felt', .93)
    song.section(walk, hill, 'nylon', 1.)
    song.section('Em B7 Em G/D C6 G/B Am7 B7',
                 'g---.e h--.bd e-.gb- d---.. e--.ga g--.dg a-C.b- h---.k', 'wood', .78)
    song.section('Em Em7 Am/C D G/B E7 Am7 D7',
                 'e---gb b----. C--.ba a-.hda g--.db j--.ed e--gec d---..', 'tine', .79)
    song.section(walk, 'e-gCbC b--.dg e--.aC b---g. C-a.ge d-g.b- a--.gh a--.da', 'felt', .94)
    song.section(home, verse, ['nylon','nylon','nylon','nylon','tine','tine','tine','tine'], 1.04)
    song.section(turn, 'b--Dba h-a.b- C--.eg d---gb C-a.ge h-.aed g----- --....', 'nylon', 1.0)
    song.section('C6 Cm G/B E7 Am7 D7 G Ds',
                 'a-.c.e v---.. d--.bg j---.e e--.g- h--d.. b----- ......', 'glass', .68)
    # A quiet second player answers in the spaces, then doubles the last
    # phrase at a sixth. Bells only land on the end of a long gesture.
    song.write(8, '...... ....a- --.... ..g.b. ...... ....g. ..a... ...h-.', 'felt', .52)
    song.write(24, '...... ...g.. ...... ..b-ag ...... ...b.. ...e.. ..h...', 'wood', .47)
    song.write(40, '....D- --.... ....e- h---.. ...d-. ..b... ....C- --....', 'glass', .54)
    song.write(62, '..g.a- h-.... g--bga d-..h. e--..g b---.. a-g.ec d---..', 'felt', .50)
    for b, chord in enumerate(song.chart):
        bass, low, inside, mid, high = song.staves[chord]
        sec, k = divmod(b, 8)
        airy = sec in (0,4,9)
        if sec == 9 and k == 7:
            song.note(b, 0, 'glass', high, 1.6, .42)
            song.note(b, 2.5, 'pick', low, .5, .47)
            continue
        song.note(b, 0, 'left' if airy else 'plunk', bass, 1.95 if airy else 1.31,
                  .56 if airy else .79, 'bass')
        if sec in (1,5,7) and k in (1,3,6):
            song.note(b, 2, 'plunk', low, .66, .46, 'bass')
        if sec in (0,2,4,6,8):
            for t, pitch in [(0.5,low),(1.,inside),(1.5,mid),(2.,high),(2.5,mid)]:
                if (airy and t in (.5,2.5)) or (k%4 == 3 and t > 1.5): continue
                song.note(b, t, 'pick', pitch, .46 if t==2.5 else .93, .34 if airy else .44)
        else:
            for j, pitch in enumerate((inside,mid,high)):
                song.note(b, 1, 'shell', pitch, .68, .53, delay=j*.017)
                if k % 4 != 3 and j != 2:
                    song.note(b, 2, 'shell', pitch, .48, .38, delay=j*.012)
        if sec in (1,3,6,7,8) and k != 7:
            song.rhythm(b, 'l..o..' if k%2 else 'l.t.o.', .285)
        if sec in (3,6) and k in (0,4): song.bed(b, .24)
        if b in (6,19,31,43,59,70,77):
            song.note(b, 1.5, 'bell', high + 12, 1.5, .28, 'reply')
    return thin_voices(song)


def river_windows():
    """Windows on the Reedy, a quiet swung quartet in B-flat, 48 bars."""
    song = Song('Windows on the Reedy', 302113, 72, swing=.59, target=-24.5,
                room=(2.08,.285), quality=3.3)
    song.staves = {
        'Bb6': (34,41,53,55,62), 'Bb/D': (38,46,53,58,62), 'Bb7': (34,46,53,56,62),
        'Cm7': (36,43,55,58,63), 'F9': (41,48,55,57,63), 'F7': (41,48,53,57,63),
        'Eb6': (39,46,55,60,63), 'Eb': (39,46,55,58,63), 'Ebm':(39,46,54,58,63),
        'Dm7': (38,45,53,60,65), 'G7': (43,50,53,59,62), 'Gm': (43,50,53,58,62),
        'Am7b5':(45,51,55,60,63), 'D7':(38,45,54,60,62), 'Gm/F':(41,50,55,58,62),
        'F/A':(45,48,53,57,60), 'C7':(36,43,52,58,64), 'Fsu':(41,48,55,58,63),
    }
    a = 'Bb6 F/A Gm Dm7 Eb6 Bb/D Cm7 F9'
    b = 'Bb6 G7 Cm7 F7 Dm7 G7 Cm7 F9'
    bridge = 'Eb Ebm Bb/D G7 Cm7 C7 Fsu F7'
    song.section(a, '....d-f. a---.gf. d-----.. ...f.a.. g-v--... d--.f-v. c-----.. .....cf.', 'felt', .75)
    song.section(b, 'g--.f.d- --..bg.. v--.dfg. a---..c. f--.acd. b-----.. g-.dvd-. c---..f.', 'tine', .95)
    song.section('Am7b5 D7 Gm Gm/F Eb Bb/D Cm7 F9',
                 'v---g-ac h--.d... u-.agf-d --...... g--.vu.. f--.d... v-----.. ..g.v-c.', 'glass', .89)
    song.section(bridge, 'g-.uvf.. h---.d-v d---f.g. b---..d. v--gd... e-g.u--. g-----.. a-f..vc.', 'felt', .95)
    song.section('Bb6 F/A Gm Bb7 Eb6 Ebm Bb/D G7',
                 'd---f-g. a--.cf.. d-----.f w---..f. g--.uvc. h--.v... f-vd--.. b--.dg..', 'tine', .90)
    song.section('Cm7 F9 Bb6 Dm7 Eb6 Ebm Bb6 Fsu',
                 'g--.vdc. a---.cf. d--.g--f f----... v---gc.. h-v..d.. d------- ...c....', 'felt', .71)
    song.write(8, '......u. ......f. ........ ....v... ........ ....f-d. ........ ..v-g...', 'nylon', .50)
    song.write(16, '........ ....c-d. ........ ..u-.g.. ......v. ......f. ....d.g. ........', 'felt', .49)
    song.write(32, '......u. ....f... ..u---.. ..f...d. ........ ...u..h. ......u. ...f....', 'bow', .41)
    for i, chord in enumerate(song.chart):
        bass, fifth, lo, mid, top = song.staves[chord]
        sec, k = divmod(i,8)
        intro = i < 4 or i > 43
        song.note(i, 0, 'plunk', bass, 2.64 if intro else 1.63, .66, 'bass')
        if not intro and k not in (3,7):
            song.note(i, 2 if k % 2 else 2.5, 'plunk', fifth, 1.02, .48, 'bass')
        if k in (3,7) and i < 43:
            next_bass = song.staves[song.chart[i+1]][0]
            song.note(i, 3.5, 'plunk', next_bass + (-1 if next_bass > bass else 1), .47, .39, 'bass')
        # Short chords breathe with the off-beats of the melody.
        for beat in ([1.] if intro else ([.5,2.5] if i % 2 else [0.,1.5,3.5])):
            if k in (3,7) and beat >= 2.5: continue
            for j, tone in enumerate((lo, mid, top)):
                if beat > 3 and j == 2: continue
                song.note(i, beat, 'pick' if sec in (0,3,5) else 'shell',
                          tone, 1.62 if intro else .85, .41 if beat < 3 else .33, delay=.016*j)
        if not intro and sec != 2:
            song.rhythm(i, '..t...t.' if i%2 else '....l.t.', .22)
            song.rhythm(i, 'x..ox..o' if sec in (1,4) else 'x...o...', .26)
        if i in [2,6,15,19,30,41,46]:
            song.note(i, 1.5, 'bow', top+12, 2.28, .38, 'reply')
    return thin_voices(song)


RECORDS = {'five_flowers': five_flowers, 'river_windows': river_windows}
