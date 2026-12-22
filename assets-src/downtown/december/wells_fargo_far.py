"""15 S. Main beyond 150 m: plain walls, one strip of glass for each run of lit
or dark rooms, and the fins as single lines from the first to the ninth row."""
from wells_fargo_center import *  # noqa: F401,F403


def runs(w, a, b, n, y0, y1, key, chance=.27):
    """The same rooms as in the near model, neighbours of one kind joined."""
    p = (b-a+FIN)/n
    i, out = 0, []
    while i < n:
        k = min(n-i, 1+int(4.6*pick(*key, i)))
        on = pick(*key, i, 2) < chance
        end = a+p*(i+k)-(FIN if i+k == n else FIN/2)
        if out and out[-1][2] == on:
            out[-1][1] = end
        else:
            out.append([a+p*i-(FIN/2 if i else 0), end, on, i])
        i += k
    for x0, x1, on, i in out:
        w.clear(x0, x1, y0, y1, .05, NAVY, lit(*key, i) if on else dark(*key, i), False, .93)


def grid(w, a, b, n, key, first=0):
    p = (b-a+FIN)/n
    for r in range(first, 9):
        runs(w, a, b, n, SILL[r], HEAD[r], (key, r))
    for i in range(1, n):
        c = a+p*i-FIN/2
        w.quad(c-FIN*.55, c+FIN*.55, SILL[first], HEAD[8], .10, WHITE, light=.97)


def spine(w, a, b, y0, key):
    w.quad(a, b, y0, DECK, .05, NAVY2, METAL)
    for r in range(9):
        s, h = SILL[r]-.32, HEAD[r]-.10
        if h < y0+.5:
            continue
        s = max(s, y0)
        for i in range(2):
            on = pick(key, r, i) < .42
            w.clear(a+(b-a)*i/2, a+(b-a)*(i+1)/2, s, h, .10, NAVY, lit(key, r, 2*i) if on else dark(key, r, 2*i))
        if r < 8:
            w.quad(a, b, h+.12, h+.42, .10, MULL)
    for t in (.21, .79):
        x = a+(b-a)*t
        w.quad(x-.07, x+.07, y0, DECK, .15, MULL)


def build(b):
    m, o = b.m, b.o
    s, e, n, w = b.s, b.e, b.n, b.w
    for q in (s, e, n, w):
        q.quad(0, q.width, -1.2, TOP-.55, 0, WHITE, light=(.95, .95, 1.02, 1.02))
        q.quad(.3, q.width-.3, HEAD[7]+.18, HEAD[7]+.30, .06, WHITE2, light=.92)
    a = (s.width-(20*PITCH-FIN))/2
    grid(s, a, s.width-a, 20, 1)
    a = (n.width-(20*PITCH-FIN))/2
    grid(n, a, n.width-a, 20, 3)
    for q, plan, key, west in ((e, EAST, 2, False), (w, WEST, 4, True)):
        grid(q, *plan[0], key)
        grid(q, *plan[2], key+10, 3 if west else 0)
        spine(q, *plan[1], 6.6 if west else 4.95, 32 if west else 31)
    # Roof, parapet, the long box with its plant court.
    r = ring([SW, SE, NE, NW])
    sweep(m, r, [(0, TOP-.55), (.11, TOP-.5), (.11, TOP), (-.40, TOP), (-.40, DECK)], [LINE, WHITE, WHITE, WHITE2], o)
    flat(m, Polygon(r).buffer(-.4, join_style=2), DECK, ROOF, o)
    box = [(226.53, -484.71), (239.25, -479.74), (250.88, -509.63), (238.35, -514.64)]
    end = [(241.18, -522.15), (253.32, -517.55)]
    full = ring([box[0], box[1], end[1], end[0]])
    sweep(m, full, [(0, DECK), (0, 42.40)], WHITE, o)
    flat(m, Polygon(box), 42.36, ROOF, o)
    court = Polygon([box[2], end[1], end[0], box[3]])
    flat(m, court, 39.4, ROOF2, o, light=.72)
    b.wall(box[2], box[3]).quad(0, 13.5, 39.4, 42.36, 0, WHITE2, light=.72)
    f = b.wall(box[0], box[1])
    f.quad(0, f.width*.5, DECK+.3, 41.4, .06, WHITE2)
    for q, x0, x1, ins in ((w, 20.0, 31.6, 2.35), (e, 21.4, 32.9, 2.05)):
        c = [q.at(x0, .0), q.at(x1, .0), q.at(x1, -ins-.4), q.at(x0, -ins-.4)]
        block(m, [(p[0]+o[0], p[1]+o[2]) for p in c], TOP-.2, 39.18, WHITE, o, top=ROOF2, bevel=0)
    turn = math.atan2(SE[1]-SW[1], SE[0]-SW[0])
    block(m, rect(235.95, -479.42, 5.6, 2.5, turn), DECK, 37.3, "d9c9a4", o, top=ROOF2, bevel=0)
    block(m, rect(240.2, -506.0, 1.9, 4.6, turn), 42.36, 43.1, "dfcfab", o, top=ROOF2, bevel=0)
    # The street: shop fronts, awnings, the front door, the court.
    for q, spans in ((e, ((1.75, 9.65, -.2, 2.86, GREEN), (10.75, 18.85, .3, 2.86, CORAL), (19.95, 25.10, 1.1, 2.86, GREEN))),
                     (n, ((4.2, 8.7, 2.8, 5.6, GREEN), (19.9, 24.4, 2.6, 5.6, GREEN))),
                     (w, ((2.65, 5.95, 2.5, 5.6, GREEN), (8.7, 13.2, 2.3, 5.6, GREEN)))):
        for x0, x1, y0, y1, c in spans:
            q.quad(x0, x1, y0, y1, .12, "a07850", SHOP, .1+.03*x0 % .4)
            y = y1+.28 if q is e else y1
            q.poly(((x0-.1, y-.55, 1.1), (x1+.1, y-.55, 1.1), (x1+.1, y, .1), (x0-.1, y, .1)), blend(c, MILK, .5))
    x0, x1 = EAST[1]
    e.quad(x0, x1, 1.27, 4.4, .12, "c9a070", SHOP, .12, 1., (.53, .75, .31, .62))
    e.bar(x0-1.25, x1+.75, 4.42, 4.98, 0, 2.2, WHITE, ends="lrtb")
    n.quad(12.7, 15.2, 2.3, 6.0, .12, TEALC)
    w.quad(14.8, 18.0, 1.6, 6.0, .12, "46587f")
    w.bar(14.3, 18.5, 4.80, 5.12, 0, 1.55, WHITE, ends="lrtb")
    for x, z, t, c in ((2.4, 2.9, 6.6, "84a05a"), (12.9, 3.1, 7.4, "b3a453")):
        px, pz = world(w, o, x, z)
        y = b.ground("w", x)
        lathe(m, px, pz, [(.3, y+.3), (1.06, y+1.2), (.72, y+t*.55), (0, y+.9+t*.86)], [blend(c, "4f6a45", .3), c, blend(c, "ecd58a", .12)], o, 6)
