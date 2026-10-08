# b40 EVENTS: the Greenville year (schedule)

How the calendar works today (unchanged): game day 0 is the 1st of the month you first launched the game, and each game day is one calendar day (about 20 real minutes: 9 min day, 5 dusk, 2 dawn, 4 night). So the game year is the real year, and the season follows the month (Mar-May spring, Jun-Aug summer, Sep-Nov fall, Dec-Feb winter). A festival weekend (Fri-Sun) lasts about one real hour; a Saturday Market morning about 4 real minutes of daylight. Free play can still host any event at any time (pause menu, festival picker).

Every event below is real, on its real dates and streets. Main Street is closed to every car, parked car, bus and trolley while a festival is on (the existing closure API).

| Event | Game-calendar rule | Hours (game clock) | Where (real footprint) |
|---|---|---|---|
| Saturday Market (TD Saturday Market) | every Saturday, May to October | 08:00-12:00 | S Main St between Washington St and McBee Ave (the market sits at Main and McBee) |
| Artisphere | Mother's Day weekend: the Fri-Sun ending on the 2nd Sunday of May | 10:00-20:00 | S Main St from Wardlaw St to E Court St (the real closure), artist tents both curbs, stage at the Peace Center |
| Fall for Greenville | the 2nd weekend of October (Fri-Sun round the 2nd Saturday) | 11:00-22:00 | Main St from Augusta St to North St (the real closures: S Main Augusta-Broad, N Main Broad-North) |
| Poinsettia Christmas Parade | the 1st Saturday of December | street closed 17:00-21:00, parade rolls 18:30-20:30 | starts at Augusta St and runs north on Main St to North St, Santa last |

Changes from 2.18: Artisphere moves from "the weekend round the 2nd Saturday" to Mother's Day weekend and grows from Broad-Court to Wardlaw-Court; Fall for Greenville's footprint is Augusta-North (was Hyatt-Fluor Field, past both real ends); the parade moves from the 1st Sunday to the 1st Saturday, 6:30 pm, on the real northbound route (was Hyatt to the Peace Center, southbound).

Simplification (flagged, not a verified fact): on the Fall for Greenville Saturday the Saturday Market does not set up in the game, because the festival already fills that block of Main St.

## What changes in the world

Shared by all four: barriers at the closed ends, no traffic or parked cars on the closed stretch, festival banners, a crowd that fills the street (one instanced mesh per event, nearby people swapped for dressed townsfolk), a crowd hum, a map marker, and a title card when the event opens ("This weekend: ...").

- **Saturday Market:** white farm-stall tents on both curbs with produce on the counters (peaches, tomatoes, greens, flowers, bread), crates and baskets, the eight existing market counters (gifts "to go"), a strolling morning crowd, and a quieter hum.
- **Artisphere:** artist tents with framed work on both curbs, sculpture on plinths down the middle, street performers (a busker, a juggler, a living statue) at a few corners, banners, and the stage at the Peace Center.
- **Fall for Greenville:** food tents along both curbs with a steaming grill, food trucks, three music stages along Main St, banners, bins, a dense crowd, and the festival sound (crowd, sizzling grills, a distant band).
- **Christmas Parade (ambient, the real night):** the crowd stands two deep on both curbs facing the street, wreaths on the lamp posts, floats and a marching band roll north from Augusta St at walking pace, Santa's float last.

## The one calm activity per event

Ambient townsfolk give no missions. Each activity is self-led (no giver), shown as a small seasonal toast, and pays once per year with a stamp; nothing is lost by missing a year.

| Event | Activity | How it works | Reward |
|---|---|---|---|
| Saturday Market | **A basket for a friend** | linger at three farm stalls (a few seconds each) | a bag of peaches in your gift bag, to give any friend; stamp |
| Artisphere | **Visit three artist tents** | linger at three artist tents | stamp + Artisphere print for your home (existing decor) |
| Fall for Greenville | **Taste tour** | linger at three food tents | stamp + festival poster for your home (existing decor) |
| Christmas Parade | **Curbside for Santa** | be on Main St while the parade rolls for 15 s | stamp |

The older parallel activities for these events (events_content "deliver"/"eat_at"/"photo" rows, the events.json "attend" rows, and seasonal's "stage hop" / "sculpture walk") are retired so each event has exactly one.

## The story parade (Mary's "Ride for Everyone")

The trick show now runs on the real Main St instead of a bounded set: the rider rolls north with Santa's float from Court Square (McBee Ave) past Washington and Coffee St to the finish at North St, the real last stretch of the parade route, at evening. Main St is closed for it (no cars, parked cars, buses or the trolley), the crowd lines the real sidewalks (curb side of the real kerb, clear of lamp posts and street trees), wreaths go on the real lamp posts, bunting crosses the street. The trick show itself (combo, cheer meter, crowd requests, Easy/Medium/Hard trick counts, 60 s route, goals) is unchanged. The rider is carried along the route, so nothing can block them or let them fall out of it. Old saves mid-mission start the same way (the quest step is unchanged).

## Map and journal: what's on

`Events.whats_on_line()` returns "On today: Saturday Market on Main (until 12:00)" or "" and `Events.next_line()` returns "Next: Artisphere, Fri May 8"; UX places them.
