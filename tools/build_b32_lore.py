#!/usr/bin/env python3
"""Idempotent b32: real, sourced Greenville history woven into every mission (docs/CHECKPOINT-b32-lore-intuitive.md).

Every step note, card and line below was checked against the cited page (web research, 2026-10-03).
Characters stay fictional; historical people appear only as history. Nothing new is put in the
mouths of the story NPCs who may be real people (Knox White, Mary McGowan, Steve Eager, Shannon
Lavrin, Main St Mike, Tina Belge): their quests teach through narrator-voice notes.

Writes, in both data/ and game/data/content/:
  quests.json    step "lore" {title, text, source, url, cards}, richer briefs/hints/checkpoint notes,
                 stale b30 text fixes. Quest IDs, step counts and order are unchanged (save-compatible).
  lore.json      url + source_title on every card, verified corrections, new cards (added: "b32").
  dialogue.json  a sourced "history" branch for fictional side-quest neighbors, corrected lines.
  npcs.json      text fields only (re-read right before writing; appearance keys are never touched).
"""
import json
from pathlib import Path

import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("data/activities + data/npc + game/data/content json", mirrors=True)  # b36: real data build only with --write (docs/TESTING.md)
ROOT = Path(__file__).resolve().parents[1]
def read(p): return json.loads((ROOT / p).read_text())
def write(p, v): (ROOT / p).write_text(json.dumps(v, indent=2, ensure_ascii=False) + "\n")

# --- sources (url, title, lore.json source_note category) -----------------------------------------
S = {
 "falls_marker": ("https://www.hmdb.org/m.asp?m=13733", "HMdb · Reedy River Falls: The Cradle of Greenville", "plaque"),
 "pearis_marker": ("https://www.hmdb.org/m.asp?m=14535", "HMdb · Hunting Grounds to Mill Town", "plaque"),
 "camperdown_marker": ("https://www.hmdb.org/m.asp?m=135197", "HMdb · The Falls Forgotten, 1960–2002", "plaque"),
 "restoration_marker": ("https://www.hmdb.org/m.asp?m=17380", "HMdb · Restoration and Development (Falls Park)", "plaque"),
 "liberty": ("https://www.rosalespartners.com/liberty-bridge/", "Rosales + Partners · Liberty Bridge", "widely known"),
 "mcbee": ("https://www.scencyclopedia.org/sce/entries/mcbee-vardry/", "South Carolina Encyclopedia · Vardry McBee", "museum"),
 "wyche": ("https://www.hmdb.org/m.asp?m=16466", "HMdb · Wyche Pavilion", "plaque"),
 "spill": ("https://www.justice.gov/archive/opa/pr/1999/February/069enr.htm", "U.S. Department of Justice · Colonial Pipeline plea, 1999", "widely known"),
 "main_tclf": ("https://www.tclf.org/main-street-greenville", "The Cultural Landscape Foundation · Main Street, Greenville", "widely known"),
 "heller": ("https://scencyclopedia.org/sce/?p=3256", "South Carolina Encyclopedia · Max Heller", "museum"),
 "mice": ("https://www.visitgreenvillesc.com/mice-on-main/", "VisitGreenvilleSC · Mice on Main", "widely known"),
 "peace": ("https://www.peacecenter.org/news/detail/25-years-ago-peace-center-helped-revive-downtown", "Peace Center · 25 years ago, the Peace Center helped revive downtown", "widely known"),
 "huguenot": ("https://specialevents.peacecenter.org/the-huguenot-mill/", "Peace Center · The Huguenot Mill", "widely known"),
 "huguenot_nrhp": ("https://npgallery.nps.gov/GetAsset/e8755f1c-3a39-479a-ba29-422bb1824737", "National Register · Reedy River Industrial District", "plaque"),
 "hyatt": ("https://today.bju.edu/?p=19145", "BJU Today · How downtown Greenville came back", "widely known"),
 "westin": ("https://www.historichotels.org/us/hotels-resorts/the-westin-poinsett/history", "Historic Hotels of America · The Westin Poinsett", "widely known"),
 "poinsett": ("https://www.hmdb.org/m.asp?m=9187", "HMdb · Joel Roberts Poinsett, 1779–1851", "plaque"),
 "townes": ("https://www.furman.edu/academics/charles-h-townes-lecture-series/about-charles-townes/", "Furman University · About Charles Townes", "university"),
 "gcma": ("https://gcma.org/history-gcma", "Greenville County Museum of Art · History", "museum"),
 "sigal": ("https://www.earlymusicamerica.org/web-articles/a-deep-south-collection-of-old-instruments/", "Early Music America · A Deep South Collection of Old Instruments", "museum"),
 "upcountry": ("https://upcountryhistory.org/about-the-museum/", "Upcountry History Museum · About the Museum", "museum"),
 "childrens": ("https://tcmupstate.org/greenville/about/our-story", "Children's Museum of the Upstate · Our Story", "museum"),
 "theatre": ("https://www.greenvillechamber.org/blog/2022/05/03/in-business/in-business-greenville-theatre/", "Greenville Chamber · In Business: Greenville Theatre", "widely known"),
 "fall_gvl": ("https://digital-release.wspa.com/news/top-stories/the-history-behind-greenvilles-biggest-food-festival", "WSPA 7News · The history behind Greenville's biggest food festival", "widely known"),
 "gmu": ("https://www.greenvilledowntownairport.com/history", "Greenville Downtown Airport · History", "city site"),
 "falls_nrhp": ("https://npgallery.nps.gov/AssetDetail/NRIS/73001711", "National Register · Reedy River Falls Historic Park and Greenway", "plaque"),
 "falls_bruner": ("https://rudybruneraward.lib.buffalo.edu/item/7707", "Rudy Bruner Award · Falls Park on the Reedy (2015)", "widely known"),
 "unity_open": ("https://www.foxcarolina.com/2022/05/19/greenville-community-celebrates-grand-opening-unity-park/", "Fox Carolina · Unity Park grand opening, May 2022", "widely known"),
 "unity_bridges": ("https://www.greenvillesc.gov/trails-bridges?contentId=29fd0010-e2ef-4426-b780-a5767e01bbc8", "City of Greenville · Unity Park Trails & Bridges", "city site"),
 "unity_city": ("https://www.greenvillesc.gov/1843/Unity-Park", "City of Greenville · Unity Park", "city site"),
 "spinners": ("https://www.milb.com/greenville/news/the-greenville-black-spinners-mayberry-park", "Greenville Drive · The Greenville Black Spinners and Mayberry Park", "widely known"),
 "meadowbrook": ("https://historynewsnetwork.org/article/170402", "History News Network · Greenville's Mayberry Park", "widely known"),
 "honor_tower": ("https://www.foxcarolina.com/2025/11/11/sneak-peak-honor-tower-opening-this-week-greenvilles-unity-park", "Fox Carolina · Honor Tower opens at Unity Park, 2025", "widely known"),
 "promise": ("https://rd.com/?p=1855628", "Reader's Digest · How Unity Park heals a decades-old injustice", "widely known"),
 "spinks": ("https://www.postandcourier.com/greenville/business/2nd-unity-park-bridge-opens-early-linking-greenville-businesses/article_acc4e6aa-336d-11ec-8b88-0f987a7f8d28.html", "Post and Courier · Second Unity Park bridge opens", "widely known"),
 "wetland": ("https://www.stormwater.com/home/article/55260243/unity-park-project-brings-resilience-flood-control-efforts-to-greenville", "Stormwater · Unity Park brings flood resilience to Greenville", "widely known"),
 "wetland_city": ("https://www.greenvillesc.gov/the-reedy-river-wetlands?contentId=15f549d0-135a-4222-af62-e83d5f29488d", "City of Greenville · The Reedy River Wetlands", "city site"),
 "sterling": ("https://www.hmdb.org/m.asp?m=10847", "HMdb · Sterling High School", "plaque"),
 "sterling_memorial": ("https://www.hmdb.org/m.asp?m=16217", "HMdb · Sterling High School Memorial", "plaque"),
 "greenville8": ("https://americanlibrariesmagazine.org/2017/06/01/greenville-eight-library-sit-in/", "American Libraries · The Greenville Eight", "widely known"),
 "peterson": ("https://law.justia.com/cases/federal/us/373/244/", "Peterson v. City of Greenville, 373 U.S. 244 (1963)", "widely known"),
 "survey": ("https://scdah.sc.gov/sites/scdah/files/Documents/Historic%20Preservation%20(SHPO)/Research/Historic%20Contexts/GreenvilleCity2018.pdf", "City of Greenville Historic Resources Survey (SCDAH, 2018)", "city site"),
 "cleveland_marker": ("https://www.hmdb.org/m.asp?m=16027", "HMdb · Cleveland Park", "plaque"),
 "pollinators": ("https://connections.greenvillesc.gov/2475/Pollinator-Gardens", "City of Greenville · Pollinator Gardens", "city site"),
 "conestee": ("https://www.hmdb.org/m.asp?m=15932", "HMdb · Lake Conestee in Transition", "plaque"),
 "conestee_story": ("https://www.conesteepreserve.org/our-story", "Conestee Nature Preserve · Our Story", "widely known"),
 "mcpherson": ("https://www.hmdb.org/m.asp?m=10501", "HMdb · McPherson Park", "plaque"),
 "mcpherson_sc": ("https://discoversouthcarolina.com/articles/discover-the-charm-of-mcpherson-park-in-downtown-greenville", "Discover South Carolina · McPherson Park", "widely known"),
 "hampton_pinckney": ("https://www.greenvillesc.gov/523/Hampton-Pinckney-Historic-District", "City of Greenville · Hampton-Pinckney Historic District", "city site"),
 "earle_nrhp": ("https://npgallery.nps.gov/AssetDetail/NRIS/82003856", "National Register · Col. Elias Earle Historic District", "plaque"),
 "pettigru": ("https://schpr.sc.gov/index.php/Detail/properties/S10817723028", "SC Historic Properties Record · Pettigru Street Historic District", "plaque"),
 "haynie": ("https://www.furman.edu/fu/placing-furman/haynie-sirrine-and-university-labor/", "Furman University · Placing Furman: Haynie-Sirrine", "university"),
 "trolley": ("https://www.carolana.com/SC/Transportation/railroads/sc_street_railways_greenville.html", "Carolana · Greenville's street railways", "widely known"),
 "wheatley": ("https://scafricanamerican.com/honorees/hattie-logan-duckett/", "SC African American History Calendar · Hattie Logan Duckett", "widely known"),
 "srt_history": ("https://www.traillink.com/trail-history/prisma-health-swamp-rabbit-trail", "TrailLink · Prisma Health Swamp Rabbit Trail history", "widely known"),
 "srt_scetv": ("https://scetv.org/stories/2020/scoop-prisma-health-swamp-rabbit-trail-greenville-county", "SCETV · The Prisma Health Swamp Rabbit Trail", "widely known"),
 "srt_marker": ("https://www.hmdb.org/m.asp?m=29196", "HMdb · The “Swamp Rabbit” Railroad", "plaque"),
 "srt_county": ("https://greenvillerec.com/swamprabbit/", "Greenville County Rec · Prisma Health Swamp Rabbit Trail", "county site"),
 "upstate_forever": ("https://www.upstateforever.org/blog/special-places/the-trail-that-almost-wasnt", "Upstate Forever · The trail that almost wasn't", "widely known"),
 "bcycle": ("https://www.upstateforever.org/news/upstate-forever-will-transfer-bikeshare-operations-to-the-city-of-greenville-in-late-2019", "Upstate Forever · Bikeshare moves to the City of Greenville", "widely known"),
 "tr": ("https://www.scencyclopedia.org/sce/entries/travelers-rest/", "South Carolina Encyclopedia · Travelers Rest", "museum"),
 "trailblazer": ("https://travelersrestsc.com/event-type/trailblazer-park/", "Visit Travelers Rest · Trailblazer Park", "city site"),
 "cafe": ("https://thesouthernfork.libsyn.com/website/mary-walsh-swamp-rabbit-cafe-grocery-greenville-sc", "The Southern Fork · Mary Walsh, Swamp Rabbit Cafe & Grocery", "widely known"),
 "furman_marker": ("https://www.hmdb.org/m.asp?m=14549", "HMdb · Furman University", "plaque"),
 "bell_tower": ("https://www.furman.edu/news/history-of-the-bell-tower/", "Furman University · History of the Bell Tower", "university"),
 "furman_lake": ("https://blogs.furman.edu/library-news/?p=14669", "Furman Libraries · Furman Lake", "university"),
 "old_college": ("https://thepaladin.news/14235/diversions/whos-playing-that-behind-the-bell-towers-bells/", "The Paladin · Who's playing the bell tower's bells?", "university"),
 "paris_nrhp": ("https://npgallery.nps.gov/GetAsset/b8c93452-4fe2-4649-b22c-60530b1d2314", "National Register · Paris Mountain State Park Historic District", "state park site"),
 "paris_park": ("https://southcarolinaparks.com/paris-mountain", "South Carolina State Parks · Paris Mountain", "state park site"),
 "loyalists": ("https://southcarolina250.com/story/upstate-loyalists/", "South Carolina 250 · Upstate Loyalists", "widely known"),
 "sirrine_stadium": ("https://furmanpaladins.com/facilities/paladin-stadium/6", "Furman Athletics · Paladin Stadium", "university"),
 "sirrine": ("https://www.scencyclopedia.org/sce/entries/sirrine-joseph-emory/", "South Carolina Encyclopedia · Joseph Emory Sirrine", "museum"),
 "parks_guide": ("https://assets.simpleviewinc.com/simpleview/image/upload/v1/clients/greenville-redesign/2025_ParksGardensGuide_d7819f97-5ddb-406a-bb0d-822e2234610a.pdf", "Greenville Parks & Gardens Guide 2025", "city site"),
 "lanneau": ("https://npgallery.nps.gov/GetAsset/b9cf77ea-9956-407f-af0f-0065d3502e16", "National Register · Lanneau-Norwood House", "plaque"),
 "market": ("https://local.aarp.org/place/td-saturday-market-greenville-sc.html", "AARP Local · TD Saturday Market", "widely known"),
 "textile_hall": ("https://www.hmdb.org/m.asp?m=10527", "HMdb · Textile Hall", "plaque"),
 "brandon": ("https://www.hmdb.org/m.asp?m=198782", "HMdb · Brandon Mill", "plaque"),
 "monaghan": ("https://www.hmdb.org/m.asp?m=198830", "HMdb · Monaghan Mill", "plaque"),
 "poe": ("https://www.hmdb.org/m.asp?m=198837", "HMdb · Poe Mill", "plaque"),
 "woodside": ("https://www.scencyclopedia.org/sce/entries/woodside-john-thomas/", "South Carolina Encyclopedia · John Thomas Woodside", "museum"),
 "judson": ("https://www.hmdb.org/m.asp?m=198828", "HMdb · Judson Mill", "plaque"),
 "dunean": ("https://www.hmdb.org/m.asp?m=198827", "HMdb · Dunean Mill", "plaque"),
 "bleachery": ("https://www.hmdb.org/m.asp?m=198716", "HMdb · Union Bleachery", "plaque"),
 "mills_mill": ("https://www.hmdb.org/m.asp?m=198829", "HMdb · Mills Mill", "plaque"),
 "slater": ("https://www.hmdb.org/m.asp?m=198846", "HMdb · Slater Mill", "plaque"),
 "joe_sabr": ("https://sabr.org/bioproj/person/shoeless-joe-jackson/", "SABR Biography Project · Shoeless Joe Jackson", "widely known"),
 "joe_museum": ("https://www.shoelessjoejackson.org/about", "Shoeless Joe Jackson Museum · About", "museum"),
 "joe_visit": ("https://www.shoelessjoejackson.org/visit", "Shoeless Joe Jackson Museum · Visit", "museum"),
 "joe_marker": ("https://www.hmdb.org/m.asp?m=182123", "HMdb · Joseph Jefferson Jackson", "plaque"),
 "fluor": ("https://www.milb.com/greenville/ballpark", "Greenville Drive · Fluor Field", "widely known"),
 "hampton_station": ("https://www.avisonyoung.us/w/news-release-avison-young-closes-sale-of-historic-mixed-use-development-for-11m-in-greenville-south-carolina", "Avison Young · Hampton Station sale (2024)", "widely known"),
 "sans_souci": ("https://www.hmdb.org/m.asp?m=15920", "HMdb · Sans Souci", "plaque"),
 "augusta_rd": ("https://www.postandcourier.com/greenville/business/real-estate/greenville-augusta-road-neighborhoods-timeless-appeal/article_74d27b69-2258-4d9c-a5d0-34edc793475a.html", "Post and Courier · Augusta Road neighborhoods", "widely known"),
 "zoo": ("https://www.greenvillezoo.com/", "Greenville Zoo", "city site"),
}

def note(src, title, text, *cards):
    url, source, _ = S[src]
    return {"title": title, "text": text, "source": source, "url": url, "cards": list(cards)}

# --- step lore: quest id -> {step index: note} ----------------------------------------------------
LORE = {
 # Main story (narrator voice only)
 "q_mike_pizza": {
  0: note("main_tclf", "Two lanes and a canopy", "Main Street once carried four lanes of traffic. In 1976 the city hired landscape architect Lawrence Halprin's firm, and from 1979 the street was cut to two lanes with angled parking, wide sidewalks and hundreds of trees.", "lore_main_trees"),
  # b33 (tools/content/patch_b33_missions.py): one pizza, then back to Mike. The return carries the mice note
  # and the Hyatt card, so every card the old four-step shift awarded stays obtainable.
  1: note("mice", "Nine bronze mice", "Mice on Main began as Jim Ryan's 2000 high-school senior project, inspired by Goodnight Moon. Sculptor Zan Wells cast nine bronze mice, hidden between the Hyatt and the Westin Poinsett.", "lore_mice", "lore_hyatt"),
 },
 "q_steve_concert": {
  0: note("fall_gvl", "Fall for Greenville, 1982", "Fall for Greenville began in 1982 as a one-day festival in front of the Hyatt. About 14 restaurants took part, and roughly 20,000 people came: twice what organizers expected."),
  1: note("peace", "A stage on an old factory site", "The Peace Center opened with a gala on November 19, 1990. Its riverside site had held an abandoned coach factory, a mayonnaise plant and the 1882 Huguenot Mill, which was restored for the complex.", "lore_peace_center"),
 },
 "q_shannon_tour": {
  0: note("restoration_marker", "A garden club starts a park", "In 1967 the Carolina Foothills Garden Club began reclaiming the neglected land by the falls. Furman gave the first six acres, and decades of work led to Falls Park.", "lore_camperdown"),
  1: note("liberty", "One cable, two leaning towers", "The Liberty Bridge opened on September 10, 2004. Designed by Miguel Rosales, it hangs from a single cable strung from two 90-foot towers that lean out over the gorge, and it cost $4.5 million.", "lore_liberty_bridge"),
  2: note("westin", "A 1925 skyscraper", "The 12-story Poinsett Hotel opened on Main Street in 1925 as one of Greenville's first skyscrapers. After a $20 million restoration it reopened as the Westin Poinsett in October 2000.", "lore_westin_poinsett"),
  3: note("falls_marker", "Swims, skates and baptisms", "The falls marker remembers when dams made pools for summer swimming and winter skating. Ministers baptized in the river, and bath houses charged 25 cents for a towel and soap.", "lore_bath_houses"),
 },
 "q_tima_daycare": {
  0: note("mcpherson_sc", "A train in the oldest park", "McPherson Park, given to the city in 1884, is Greenville's oldest public park. Children once rode a miniature train there; its narrow concrete bridges still cross Richland Creek.", "lore_mcpherson"),
  1: note("childrens", "80,000 square feet of play", "The Children's Museum of the Upstate opened on Heritage Green on July 31, 2009, with more than 80,000 square feet of hands-on exhibits.", "lore_childrens"),
  2: note("wheatley", "Care in community", "In 1919 Hattie Logan Duckett founded Greenville's Phillis Wheatley Association, a community center serving Black girls, boys and families at a time when the city's facilities were segregated."),
 },
 "q_mary_parade": {
  0: note("poinsett", "The poinsettia's namesake", "Greenville's statue of Joel Roberts Poinsett honors the first U.S. minister to Mexico (1825–1829). The red winter plant named for him reached the United States in 1828.", "lore_poinsett"),
  1: note("bcycle", "Bikeshare, 2013", "Greenville B-cycle launched in March 2013 with 10 stations and 50 bikes, run by Upstate Forever with the Greenville Health System. The City took it over in late 2019."),
  2: note("srt_scetv", "A trail that grew", "The Swamp Rabbit Trail opened in 2009 as a greenway of about nine miles. The main trail now runs about 22 miles and sees more than half a million users a year.", "lore_srt_opening"),
  3: note("srt_marker", "Where the name came from", "The trail follows a railroad begun in 1888. Greenvillians riding it on picnic outings nicknamed the little train the Swamp Rabbit, and the trail kept the name.", "lore_srt_rail"),
 },
 "q_knox_district": {
  0: note("falls_bruner", "What a park can start", "Falls Park cost about $13.5 million, mostly from the city's hospitality tax, and is credited with helping spur nearly $600 million of nearby development, including RiverPlace."),
  1: note("pearis_marker", "A wall from 1819", "Vardry McBee built a brick corn mill on the Reedy in 1819 and a stone grist mill in 1829. One wall of the brick mill still stands in Falls Park.", "lore_mcbee_mill"),
  2: note("wyche", "Paint shop, then mayonnaise", "The Wyche Pavilion began in 1904 as the paint shop of the Greenville Coach Factory, designed by J. E. Sirrine. From 1925 Eugenia Duke made Duke's Mayonnaise in the building.", "lore_wyche"),
  3: note("falls_nrhp", "On the National Register", "Both banks of the Reedy from the falls to Church Street were listed on the National Register in 1973 as the Reedy River Falls Historic Park and Greenway."),
  4: note("furman_marker", "A college above the falls", "From 1851 Furman University stood on the bluff above Reedy River Falls. The old campus later became the Bell Tower shopping center and is now County Square.", "lore_furman_move"),
 },
 # World Missions
 "q_world_unity_wetlands": {
  0: note("unity_open", "A promise of 60 acres", "Unity Park opened on May 19, 2022: 60 acres beside the Reedy in Southernside and West Greenville, taking in historic Mayberry Park.", "lore_unity"),
  1: note("wetland", "The old river channel", "The restored wetland on Unity Park's north edge marks the Reedy River's original path, before the river was diverted in 1933.", "lore_wetland_1933"),
  2: note("spinks", "A 165-foot crossing", "The Auro Bridge, a 165-foot span of weathering steel, is the largest of Unity Park's three footbridges across the Reedy.", "lore_unity_bridges"),
  3: note("wetland", "Room for floods", "More than 95 percent of Unity Park lies in the Reedy's 100-year floodplain. The banks were benched and terraced so the river can spread out safely."),
  4: note("spinners", "Mayberry Park, 1925", "In 1924 the city paid $15,000 for 15 acres of meadow in Southernside for a park for Black children, who were barred from the segregated parks. Mayberry Park opened in 1925.", "lore_mayberry"),
  5: note("spill", "A river that recovered", "On June 26, 1996, a Colonial Pipeline rupture spilled about 960,000 gallons of diesel into the Reedy downstream of the city, killing about 35,000 fish. The river has since come back.", "lore_reedy_spill"),
 },
 "q_world_unity_welcome": {
  0: note("meadowbrook", "Half a park taken", "In 1938 the city leased about half of Mayberry Park's land for Meadowbrook Park, a ballpark for an all-white minor-league team. Black fans were barred from its stands. It burned in 1972.", "lore_meadowbrook"),
  1: note("spinks", "Three bridges", "Unity Park's three footbridges are the 165-foot Auro Bridge, the 110-foot Spinks Bridge (opened October 2021, funded by the Spinks family) and a small crossing by Hudson Street."),
  2: note("promise", "“Give us a park”", "In 1939 Rev. E. B. Holloway, Greenville's first Black mail carrier, asked City Council for a replacement park. The city agreed but did not build one until Unity Park; its mural reads “A Promise Fulfilled.”", "lore_holloway"),
  3: note("honor_tower", "125 feet up", "The Wong Honor Tower opened in November 2025 to honor veterans and first responders. It stands 125 feet tall; visitors climb 176 steps or ride a glass elevator.", "lore_honor_tower"),
  4: note("spinners", "The Black Spinners", "The Greenville Black Spinners, a semi-pro team of mostly local players, made Meadowbrook their home in 1938, usually playing Monday nights when the white team was away."),
  5: note("spinners", "Toni Stone at Meadowbrook", "The Indianapolis Clowns played Meadowbrook eight times between 1953 and 1970. Their 1953 visit featured Toni Stone, the first woman to play in the Negro Leagues."),
 },
 "q_world_cleveland_pollinators": {
  0: note("cleveland_marker", "A gift of parkland", "A marker in the park records W. C. Cleveland's gift of this land to the city in the 1920s. The park follows the Reedy River and Richland Creek southeast of downtown.", "lore_cleveland_park"),
  1: note("pollinators", "A Monarch Waystation", "Cleveland Park has a certified Monarch Waystation. The city lists milkweeds, coneflowers and goldenrod among the plants it grows for pollinators."),
  2: note("survey", "A quarry turned garden", "The Rock Quarry Garden was an old stone quarry. In the 1930s the Greenville Garden Club rehabilitated it into the sunken garden you are walking to.", "lore_rock_quarry"),
  3: note("survey", "A zoo in the park", "The Greenville Zoo opened inside Cleveland Park in the 1960s, beside the creek-side paths and picnic shelters.", "lore_zoo"),
  4: note("srt_county", "The trail through the park", "The Swamp Rabbit Trail's main line runs about 22 miles, from Conestee Nature Preserve through Cleveland Park, downtown and Furman to just past Travelers Rest.", "lore_srt_length"),
 },
 "q_world_furman_echoes": {
  0: note("furman_lake", "A lake made in the 1950s", "Furman Lake is a 28-acre man-made lake, formed in the mid-1950s when the new campus's designers dammed a small tributary of the Reedy River.", "lore_furman_lake"),
  1: note("bell_tower", "Sixty bells", "The tower's carillon has 60 bells. Your three notes are an original game tune; the carillon's own players perform from a keyboard nearby.", "lore_bell_tower"),
  2: note("bell_tower", "A copy of Old Main", "The original tower, built in 1854, crowned the Richard Furman classroom building, Old Main, on the downtown campus. This replica was dedicated in 1965, paid for by the Alester G. Furman family."),
  3: note("old_college", "Old College", "Behind the tower stands Old College, the 1851 two-room building that was Furman's first in Greenville. The carillon can be played from a keyboard inside.", "lore_old_college"),
  4: note("furman_marker", "Edgefield to Greenville", "Furman was founded in 1826 in Edgefield, named for Baptist minister Richard Furman, and moved twice more before coming to Greenville in 1851.", "lore_furman_founding"),
  5: note("furman_marker", "Two moves north", "The men moved to this campus in 1958 and the women of the Woman's College followed in 1961. The old downtown grounds are now County Square."),
 },
 "q_world_hampton_relay": {
  0: note("hampton_station", "Cotton warehouses", "Hampton Station reuses cotton warehouses built around 1919, during Greenville's textile boom. It opened as a dining and shopping stop on the Swamp Rabbit Trail in 2016.", "lore_hampton_station"),
  1: note("cafe", "A cafe for the trail", "Mary Walsh and Jac Oliver started the Swamp Rabbit Cafe & Grocery in 2011 on Cedar Lane Road, beside the trail, to sell food from Upstate farms.", "lore_cafe"),
  2: note("srt_history", "Rails to trail", "The railroad was begun in 1888 as the Carolina, Knoxville and Western. After the last freight operator shut down, Greenville County bought 15 miles of corridor in 1999 for $1.3 million.", "lore_srt_corridor"),
  3: note("upstate_forever", "The trail that almost wasn't", "Saving the abandoned rail corridor through rail-banking was Upstate Forever's first project. In 2007 the hospital system gave $1 million, and the trail took its name."),
  4: note("bcycle", "Shared bikes", "Greenville B-cycle launched in March 2013 with 10 stations and 50 bikes, run by Upstate Forever with the Greenville Health System."),
  5: note("srt_scetv", "Half a million riders", "More than 500,000 people use the Swamp Rabbit Trail each year, on foot, on wheels and on handcycles like the ones Ravi's crew repairs."),
 },
 "q_world_west_end_print": {
  0: note("wyche", "Carriages and mayonnaise", "The brick Wyche Pavilion was the 1904 paint shop of the Greenville Coach Factory. From 1925 Eugenia Duke made Duke's Mayonnaise inside.", "lore_wyche"),
  1: note("survey", "A railroad neighborhood", "The West End grew around the 1853 terminus of the Greenville & Columbia Railroad. Pendleton Street's first block is the city's largest intact Victorian commercial row.", "lore_west_end"),
  2: note("fluor", "Bricks from the mills", "Fluor Field opened on April 6, 2006. Its outside walls use more than 500,000 bricks reclaimed from local textile mills.", "lore_fluor"),
  3: note("joe_museum", "Number 356", "Shoeless Joe Jackson's 1940 house was cut in half in 2006 and moved 2.1 miles to 356 Field Street, across from the ballpark: 356 for his .356 batting average.", "lore_shoeless_museum"),
  4: note("survey", "Almost called Branwood", "West Greenville was its own town from 1914 to 1948. Sitting between Brandon and Woodside mills, its founders nearly named it Branwood. Pendleton Street is now an arts district.", "lore_vwg"),
  5: note("huguenot_nrhp", "The first plaids", "The 1882 Huguenot Mill, by the Reedy, was one of the first steam-powered mills in the Piedmont and the first in the state to make plaids.", "lore_huguenot"),
 },
 "q_world_reedy_field_notes": {
  0: note("cleveland_marker", "Creek and river", "Cleveland Park sits where Richland Creek meets the Reedy, on land the Cleveland family gave the city in the 1920s.", "lore_cleveland_park"),
  1: note("falls_marker", "Named for its reeds", "The Reedy River takes its name from the reeds, native river cane, that once grew close along its banks.", "lore_reedy_name"),
  2: note("srt_scetv", "Why “Swamp Rabbit”?", "Locals say the old railroad got its nickname because the train hopped along the tracks like the swamp rabbits that live by the river. Historians offer other stories too."),
  3: note("promise", "What the land was used for", "Parts of old Mayberry Park were later taken for a police shooting range and a public works yard with a landfill. Unity Park returned the land to people.", "lore_holloway"),
  4: note("survey", "The Garden Club's quarry", "The Greenville Garden Club began turning the park's old stone quarry into the Rock Quarry Garden in the 1930s.", "lore_rock_quarry"),
  5: note("survey", "Neighbors next door", "The Greenville Zoo, opened inside Cleveland Park in the 1960s, shares the park with the trail, the creek and the Rock Quarry Garden.", "lore_zoo"),
 },
 "q_world_cleanville": {
  0: note("promise", "From landfill to lawn", "Parts of old Mayberry Park were once given over to a landfill, trash incinerators and garbage-truck parking. Today's clean lawns here are part of a long-promised return."),
  1: note("spinners", "Built for children", "Mayberry Park opened in 1925 on 15 acres the city bought for Black children, who were barred from Greenville's segregated parks. The Sterling High Tigers practiced here.", "lore_mayberry"),
  2: note("spill", "Clean water", "After the 1996 diesel spill, Colonial Pipeline pleaded guilty in 1999 and paid a then-record $7 million Clean Water Act fine.", "lore_reedy_spill"),
  3: note("conestee", "Where the sediment went", "Downstream, Lake Conestee formed behind a mill dam built around 1892. Sediment from upstream filled most of its 130 acres; it is now Conestee Nature Preserve.", "lore_conestee"),
 },
 "q_world_reedy_relay": {
  0: note("unity_open", "A $60 million park", "Unity Park's grand opening on May 19, 2022, capped a $60 million investment in 60 acres along the Reedy.", "lore_unity"),
  1: note("spinners", "Practice field", "Before Unity Park, the Sterling High Tigers practiced at Mayberry Park, and the Black Spinners played next door at Meadowbrook."),
 },
 "q_world_fluor_batting": {
  0: note("fluor", "The Greenville Monster", "Fluor Field copies Fenway Park's dimensions, with a 30-foot “Green Monster” wall holding a hand-operated scoreboard and a Pesky's Pole in right field.", "lore_fluor"),
  1: note("joe_sabr", ".356", "Joe Jackson's .356 lifetime batting average is still one of the highest in major-league history. He started mill work as a child and joined the Brandon Mill team at 13.", "lore_shoeless"),
 },
 # Side quests (fictional neighbors)
 "q_first_wheels": {
  0: note("cafe", "Since 2011", "The Swamp Rabbit Cafe & Grocery opened in 2011 beside the trail, started by Mary Walsh and Jac Oliver to sell local food.", "lore_cafe"),
  1: note("srt_county", "22 miles of trail", "The main Swamp Rabbit Trail runs about 22 miles from Conestee to just past Travelers Rest; with its branches the county network is about 32 miles.", "lore_srt_length"),
  2: note("tr", "A real travelers' rest", "After the wagon road to Asheville was finished in 1794, drovers crowded the Buncombe Road each fall and stayed overnight here. The post office opened in 1808; the town incorporated in 1891.", "lore_tr_name"),
  3: note("tr", "Two depots", "When the railroad came, neighbors in the upper and lower parts of Travelers Rest each wanted the station, so two were built.", "lore_tr_depots"),
 },
 "q_ebike_upgrade": {
  0: note("srt_scetv", "Half a million a year", "More than 500,000 people use the Swamp Rabbit Trail each year, which is why the county counts them with trail counters."),
  1: note("trailblazer", "Saturday concerts", "Trailblazer Park's pavilion hosts the Travelers Rest Farmers Market, and its open-air amphitheater holds up to 1,500 people for free summer concerts.", "lore_trailblazer"),
  2: note("furman_marker", "A campus moved north", "Furman's men moved to the new campus north of the city in 1958, and the women followed in 1961.", "lore_furman_move"),
 },
 "q_jetpack_licence": {
  0: note("gmu", "Since 1928", "Greenville Downtown Airport opened in 1928 as Greenville Municipal Airport and received its first airmail flight in 1930.", "lore_kgmu"),
  1: note("gmu", "Amelia Earhart was here", "Amelia Earhart visited the downtown airport from November 12 to 14, 1931.", "lore_earhart"),
  2: note("gmu", "Gliders in wartime", "From 1942 to 1945 the field served as an Army Air Corps glider base."),
  3: note("camperdown_marker", "A view hidden for 40 years", "From 1960 the four-lane Camperdown Bridge crossed right over the falls you are flying above. It came down in 2002, clearing the way for Falls Park.", "lore_camperdown_built"),
  4: note("gmu", "The busiest in the state", "The downtown airport calls itself the busiest general aviation airport in South Carolina. It was Greenville's commercial airport until 1962."),
 },
 "q_pilot_licence": {
  0: note("paris_park", "A lone mountain", "Paris Mountain is a monadnock, a lone mountain rising from otherwise flat land. The state park has 17 miles of trails.", "lore_paris_name"),
  1: note("bell_tower", "From the air", "The lakeside bell tower below copies the 1854 tower of Furman's downtown Old Main. It was dedicated in 1965.", "lore_bell_tower"),
  2: note("gmu", "A 1953 terminal", "The downtown airport's terminal dates from 1953; commercial flights moved away in 1962, leaving the field to general aviation."),
 },
 "q_sightseeing_flight": {
  0: note("fluor", "A Fenway copy", "From above you can see Fluor Field copies Fenway Park, down to a 30-foot left-field wall. It opened in 2006.", "lore_fluor"),
  1: note("bleachery", "Sanforized", "Union Bleachery finished cloth rather than spinning it. It was one of four original plants worldwide licensed for the Sanforizing anti-shrink process.", "lore_union_bleachery"),
  2: note("gmu", "The field below", "You are landing where Amelia Earhart touched down in November 1931.", "lore_earhart"),
 },
 "q_mill_memories": {
  0: note("judson", "Named for a professor", "Built in 1910–12 as Westervelt Mill, Judson Mill was renamed for Furman math professor Charles Judson. It was the first Greenville mill village to sell its houses to workers.", "lore_judson"),
  1: note("brandon", "A village in five years", "Brandon Mill's village grew from 66 to 420 houses in five years. By 1918 it had a ballpark, a school, two churches, a nursery and a community house.", "lore_brandon"),
  2: note("joe_marker", "How he got the name", "In 1908, with the Greenville Spinners, Joe Jackson batted in his stocking feet because new spikes had blistered him. A fan's shout of “shoeless” stuck.", "lore_shoeless_name"),
  3: note("survey", "Mill houses sold", "In the twelve years after World War II, 90 percent of Greenville County's mill houses were sold, many to the families who lived in them.", "lore_mill_villages"),
 },
 "q_barista_rush": {
  0: note("hampton_station", "Cotton warehouses", "Hampton Station's buildings were cotton warehouses, built around 1919 during Greenville's textile boom.", "lore_hampton_station"),
  1: note("trolley", "The trolley to Poe Mill", "Greenville's first electric trolley ran on January 11, 1901, from Main and Washington Streets out to Poe Mill.", "lore_trolley"),
 },
 "q_peanuts_at_the_drive": {
  0: note("fluor", "Opening day, 2006", "Fluor Field opened on April 6, 2006, with about 6,700 seats, as the home of the Greenville Drive.", "lore_fluor"),
  1: note("joe_visit", "The statue by the team store", "The Shoeless Joe Jackson statue was unveiled in 2002 at Main and River Streets and moved beside the Drive's team store at Fluor Field in 2018.", "lore_shoeless"),
 },
 "q_trishaw_tour": {
  0: note("spinks", "Linking both banks", "Unity Park's footbridges tie its two halves, and the Swamp Rabbit Trail, together across the Reedy.", "lore_unity_bridges"),
  1: note("wetland", "A wetland with a past", "The wetland you pass marks where the Reedy ran before it was diverted in 1933.", "lore_wetland_1933"),
  2: note("meadowbrook", "Meadowbrook", "A whites-only minor-league ballpark stood here from 1938 on land taken from Mayberry Park. It burned in 1972.", "lore_meadowbrook"),
 },
 "q_bus_loop": {
  0: note("greenville8", "The Greenville Eight", "On July 16, 1960, eight young Black people, among them Jesse Jackson, sat in at Greenville's whites-only main library and were arrested. The libraries reopened integrated that September.", "lore_greenville_eight"),
  1: note("trolley", "Trolleys to Greenlink", "Electric trolleys ran here from 1901 and buses from about 1924. The city took over the bus system and named it Greenlink in 2007.", "lore_trolley"),
  2: note("hyatt", "Greenville Commons", "The Hyatt opened in 1982 with Greenville Commons, now NOMA Square. Its convention center is named for Mayor Max Heller.", "lore_hyatt"),
  3: note("survey", "“Nickle-town”", "Nicholtown, where Tasha lives, formed after the Civil War. Old-timers called it Nickle-town, because you could buy anything there for a nickel.", "lore_nicholtown"),
 },
 "q_reedy_birds": {
  0: note("falls_marker", "The Cradle of Greenville", "Greenville grew up around these falls. The river is named for the native cane, the reeds, that once lined its banks.", "lore_falls_birthplace"),
  1: note("liberty", "Floating over the falls", "The Liberty Bridge's deck curves away from the falls, held by one cable from two leaning 90-foot towers, so walkers look back at the cascade.", "lore_liberty_length"),
  2: note("spinks", "Weathering steel", "The 165-foot Auro Bridge is built of weathering steel, which rusts to a protective brown that suits the river.", "lore_unity_bridges"),
  3: note("spill", "35,000 fish", "The 1996 diesel spill killed about 35,000 fish along 23 miles of the Reedy. Hollis counts every heron as a sign the river came back.", "lore_reedy_spill"),
 },
 "q_mural_hunt": {
  0: note("brandon", "Named for a hamlet near Belfast", "Brandon Mill, finished in 1901, was renamed after a textile hamlet near Belfast, Ireland. It is now the West Village Lofts.", "lore_brandon"),
  1: note("bleachery", "Two million yards a week", "Renamed Union Bleachery in 1922, the plant finished about two million yards of cloth a week, the largest finishing plant in the South. Its village had a gym and a nine-hole golf course.", "lore_union_bleachery"),
  2: note("mills_mill", "American Spinning", "Oscar H. Sampson built a mill here in 1894 and the larger American Spinning Company mill across the street. It ran until 1990.", "lore_american_spinning"),
  3: note("textile_hall", "Textile Center of the South", "Textile Hall, built in 1917, hosted the Southern Textile Exposition and earned Greenville the title Textile Center of the South. By 1946 the city called itself the Textile Capital of the World.", "lore_textile_center"),
 },
 "q_tr_shop_run": {
  0: note("old_college", "Old College", "Old College, Furman's first building in Greenville (1851), now stands behind the bell tower.", "lore_old_college"),
  1: note("tr", "A post office from 1808", "Travelers Rest had a post office by 1808, long before it incorporated as a town in 1891.", "lore_tr_name"),
  2: note("tr", "Two stations", "Upper and lower Travelers Rest both wanted the railroad, so the town ended up with two stations.", "lore_tr_depots"),
 },
 "q_ranger_patrol": {
  0: note("paris_nrhp", "Built by the CCC", "Civilian Conservation Corps camp S-90 built Paris Mountain State Park, which opened on June 1, 1937. The CCC camp closed in September 1940.", "lore_paris_ccc"),
  1: note("paris_nrhp", "Reservoir Number 2", "Lake Placid began as Reservoir #2 of the Paris Mountain Water Company, which sent Greenville its first piped water in 1888. A granite dam holds it back.", "lore_paris_water"),
  2: note("loyalists", "Named for a Loyalist", "Paris Mountain is named for Richard Pearis, an Irish-born trader. A Loyalist in the Revolution, he lost his lands and spent his last years in the Bahamas.", "lore_paris_name"),
 },
 "q_unity_kids": {
  0: note("spinners", "A park for children", "Mayberry Park opened in 1925 as the city's park for Black children. Unity Park includes it today.", "lore_mayberry"),
  1: note("unity_open", "Opening day", "Unity Park opened to the public on May 19, 2022.", "lore_unity"),
  2: note("honor_tower", "176 steps", "The Wong Honor Tower, opened in November 2025, is 125 feet tall: 176 steps, or a glass elevator.", "lore_honor_tower"),
  3: note("spinks", "The main crossing", "The Auro Bridge is 165 feet long, the biggest of the park's three footbridges.", "lore_unity_bridges"),
  4: note("spinners", "Toni Stone", "In 1953 Toni Stone, the first woman to play in the Negro Leagues, played at Meadowbrook Park, on this land, with the Indianapolis Clowns."),
 },
 "q_saturday_market": {
  0: note("market", "Market on Main", "The Saturday Market began on April 26, 2003, on East Court Street and moved onto Main Street in 2007."),
  1: note("main_tclf", "Shade for breakfast", "The trees shading the patio date to the 1979 Main Street redesign by Lawrence Halprin's firm.", "lore_main_trees"),
 },
 "q_furman_lake_fishing": {
  0: note("furman_lake", "Swan Lake", "Furman Lake, also called Swan Lake, covers 28 acres and was made in the mid-1950s.", "lore_furman_lake"),
  1: note("furman_lake", "Gardens by the water", "Around the lake are a Japanese garden, a replica of Thoreau's cabin and the Janie Earle Furman Rose Garden, established in 1961."),
  2: note("paris_park", "The mountain behind", "The ridge behind the lake is Paris Mountain, a monadnock rising alone from the Piedmont.", "lore_paris_name"),
 },
 "q_skate_school": {
  0: note("wetland_city", "Wetlands that work", "Unity Park's restored wetlands provide habitat, filter water and help absorb floods.", "lore_wetland_1933"),
  1: note("wetland", "Mostly floodplain", "More than 95 percent of the park lies in the Reedy's 100-year floodplain; its banks were terraced so the river can spread out."),
  2: note("honor_tower", "The tower", "The Wong Honor Tower, 125 feet tall, opened in 2025 to honor veterans and first responders.", "lore_honor_tower"),
 },
 "q_statue_photo_hunt": {
  0: note("heller", "Mayor Max Heller", "Max Heller fled Vienna after the 1938 Nazi takeover and reached Greenville that August. As mayor from 1971 to 1979 he won federal money for the downtown rebuild.", "lore_heller"),
  1: note("poinsett", "Poinsett Bridge, 1820", "Joel Poinsett's name is also on Poinsett Bridge, a stone arch built in 1820 on the State Road in northern Greenville County, perhaps the oldest bridge in South Carolina.", "lore_poinsett_bridge"),
  2: note("townes", "An idea on a bench", "Charles Townes, born in Greenville in 1915, shared the 1964 Nobel Prize in Physics. The maser idea came to him on a park bench, so his statue sits on one.", "lore_townes"),
  3: note("sterling_memorial", "Two students on the steps", "Maria Kirby-Smith's 2006 Sterling memorial stands at North Main and Washington, outside the old Woolworth's where Sterling students held sit-ins.", "lore_sterling_statue"),
  4: note("sterling", "Founded in 1896", "Rev. D. M. Minus founded Sterling as Greenville Academy in 1896. It became the county's first Black public high school in 1929, burned in 1967 and closed in 1970. Jesse Jackson graduated there in 1959.", "lore_sterling_founding"),
 },
 "q_paperclip_climb": {
  0: note("paris_park", "A monadnock", "The switchbacks climb Paris Mountain, a monadnock: a lone mountain rising from otherwise flat land.", "lore_paris_name"),
  1: note("paris_nrhp", "Four lakes", "The park on the mountain has four lakes, Placid, Mountain, Buckhorn and North Lake, and about 1,700 acres.", "lore_paris_lakes"),
  2: note("paris_nrhp", "Water for the city", "From 1888 the mountain's reservoirs supplied Greenville's water, before the land became a state park in 1935.", "lore_paris_water"),
 },
 "q_tunnel_secret": {
  1: note("sirrine_stadium", "Furman's home field", "Sirrine Stadium's first game, on October 31, 1936, was a 14–13 Furman win over Davidson. Furman played here for 45 seasons, the last in 1980.", "lore_sirrine"),
  2: note("sirrine", "Engineer of mills", "J. E. Sirrine opened his Greenville firm in 1903. By 1920 it had engineered 64 mills and 1,600 village houses, and he designed Textile Hall.", "lore_sirrine_engineer"),
 },
 "q_counter_census": {
  0: note("tr", "On the Buncombe Road", "Travelers Rest grew where drovers stopped on the Buncombe Road on their way to and from the mountains.", "lore_tr_name"),
  1: note("old_college", "Furman's first building", "Old College, built in 1851, stands behind the bell tower beside the lake.", "lore_old_college"),
  2: note("cafe", "Halfway stop", "The Swamp Rabbit Cafe sits roughly halfway between Greenville and Travelers Rest, beside the trail.", "lore_cafe"),
  3: note("spinks", "Three bridges", "Unity Park's three footbridges carry the trail across the Reedy.", "lore_unity_bridges"),
  4: note("srt_history", "$1.3 million", "Greenville County bought 15 miles of abandoned rail corridor for $1.3 million in 1999. Ted's mile codes run along it.", "lore_srt_corridor"),
 },
 "q_hammock_tour": {
  0: note("restoration_marker", "Falls Cottage", "The Carolina Foothills Garden Club bought and restored Falls Cottage, the small house in Falls Park, in 1975.", "lore_falls_cottage"),
  1: note("wetland", "Room for the river", "Unity Park was shaped to give the Reedy room to flood: more than 95 percent of it is floodplain."),
  2: note("cleveland_marker", "A family gift", "A marker records W. C. Cleveland's gift of this parkland to the city in the 1920s.", "lore_cleveland_park"),
 },
 "q_courier_sprint": {
  0: note("hyatt", "Max Heller's convention center", "The Hyatt's convention center is named for Max Heller, the mayor who championed downtown's revival.", "lore_heller"),
  1: note("huguenot", "Mills on the river", "The Peace Center campus includes the 1882 Huguenot Mill, a reminder that mills once lined the Reedy downtown.", "lore_huguenot"),
 },
 "q_food_crawl": {
  0: note("survey", "Its own town", "The Village of West Greenville was a separate town from 1914 until it merged with Greenville in 1948.", "lore_vwg"),
  1: note("augusta_rd", "The road to Augusta", "Augusta Road has been the route toward Augusta, Georgia, since the 1830s. A trolley line and paving around 1900 brought churches, schools and new neighborhoods.", "lore_augusta_road"),
  2: note("fall_gvl", "Fourteen restaurants", "The first Fall for Greenville, in 1982, had about 14 restaurants. By 2022 the festival had about 45 restaurants and seven stages."),
 },
 "q_pocket_parks": {
  0: note("haynie", "Haynie-Sirrine", "Ella Mae Logan Park is in Haynie-Sirrine, where Black families began buying lots in 1887. Jesse Jackson grew up nearby on Haynie Street.", "lore_haynie"),
  1: note("parks_guide", "Small but counted", "West Washington Park covers 0.8 acres; Greenville's parks guide lists even the smallest neighborhood greens."),
  2: note("parks_guide", "Half an acre", "Railroad Mini-Park, half an acre at 32 Becker Street, is one of the city's smallest parks: Greenville's parks guide counts every green, however small."),
 },
}

# --- briefs, hints, descriptions and checkpoint notes (in-context teaching, no quizzes) ------------
TEXT = {
 "q_shannon_tour": {"intro": "Shannon's visitors need a guide. Lead a short walk through Falls Park, climb the balloon stones for their runaway pennants, and photograph Main Street, rebuilt as a tree-lined walking street from 1979, for the group album.",
   "steps": {0: {"brief": "Walk the three stops and let the group catch up at each. Release movement in the marker until its hold bar fills. There's no timer. Falls Park began as a garden club's clean-up in 1967."},
             2: {"hint": "Save a Main Street postcard for the welcome album. The street's trees and wide sidewalks date to the 1979 redesign."}},
   "checkpoints": {0: {2: "The whole group is back together at the falls where Greenville began. Now catch the runaway pennants by the bridge."}}},
 "q_tima_daycare": {"intro": "A good opening starts with useful work: build the neighborhood play yard, then bring its play kits to the downtown team."},
 "q_knox_district": {"outro_replace": ("at the riverside opening point", "on the conference district lawn"),
   "checkpoints": {2: {0: "The riverside arrival is ready for guests, on banks listed on the National Register in 1973.", 1: "The opening route connects with Falls Park's public paths, where a 1819 mill wall still stands."}}},
 "q_world_unity_wetlands": {"description": "Mira's field notes blew off her clipboard. Walk a three-stop river survey along the Reedy's restored banks, take a bank-side photo, and rebuild a wetland care plan before sharing the notes with Devon.",
   "checkpoints": {1: {0: "Field note 1: a river needs space around it. This wetland traces the Reedy's channel from before 1933.", 1: "Field note 2: people need a clear route while habitat has room beside it. Almost all of Unity Park is floodplain.", 2: "Field note 3: keep the view open. The Auro Bridge ahead spans 165 feet of river."}}},
 "q_world_unity_welcome": {"steps": {1: {"hint": "Bring the packed welcome kit to the Spinks Bridge land approach (the 110-foot bridge, opened in 2021)."}},
   "checkpoints": {2: {0: "Route note: mark the playground as a place to pause. Mayberry Park was built here in 1925 for Black children.", 3: "Route note: Honor Tower, 125 feet tall, opened in 2025. The ground-level view works for everyone."}}},
 "q_world_cleveland_pollinators": {"checkpoints": {0: {0: "Garden note 1: pollinators need food and a place to raise young. Milkweed feeds monarch caterpillars.", 2: "Garden note 3: nectar, host plants, shelter and water. The park keeps a certified Monarch Waystation."}}},
 "q_world_furman_echoes": {"steps": {4: {"brief": "Ellis has the sound; now make the paper sleeve. Match the bell-tower silhouette using the cross-flip ink pads. The tower copies Old Main's 1854 tower from the downtown campus."}},
   "checkpoints": {3: {2: "Postcard note 3: the tower links the old downtown campus, home from 1851, to this lakeside campus of 1958."}}},
 "q_world_hampton_relay": {"checkpoints": {2: {0: "First handoff complete: tool roll secured. This trail opened in 2009 as a nine-mile greenway.", 1: "Second handoff complete: you're riding the bed of a railroad begun in 1888.", 2: "Final handoff complete: the parcel made it home to Hampton's old cotton warehouses."}}},
 "q_world_west_end_print": {"checkpoints": {0: {0: "Sketch 1: repeat a small mark to suggest brick. This building was a coach factory's 1904 paint shop.", 1: "Sketch 2: leave paper between the dark shapes. Pendleton Street's first block is the city's largest Victorian commercial row.", 2: "Sketch 3: one clear silhouette. The ballpark's walls reuse 500,000 mill bricks."}}},
}

# --- lore.json: corrections, sources and new cards -------------------------------------------------
CARD_SRC = {  # existing card -> source key
 "lore_liberty_bridge": "liberty", "lore_liberty_length": "liberty", "lore_camperdown": "camperdown_marker", "lore_camperdown_built": "camperdown_marker",
 "lore_falls_birthplace": "falls_marker", "lore_pearis": "pearis_marker", "lore_mcbee": "mcbee", "lore_reedy_name": "falls_marker", "lore_reedy_spill": "spill",
 "lore_textile_center": "textile_hall", "lore_mill_villages": "brandon", "lore_judson": "judson", "lore_brandon": "brandon", "lore_monaghan": "monaghan",
 "lore_union_bleachery": "bleachery", "lore_huguenot": "huguenot", "lore_poe": "poe", "lore_shoeless": "joe_sabr", "lore_shoeless_name": "joe_marker",
 "lore_shoeless_museum": "joe_museum", "lore_fluor": "fluor", "lore_heller": "heller", "lore_main_trees": "main_tclf", "lore_mice": "mice", "lore_hyatt": "hyatt",
 "lore_townes": "townes", "lore_poinsett": "poinsett", "lore_sterling_statue": "sterling_memorial", "lore_peace_center": "peace", "lore_heritage_green": "theatre",
 "lore_gcma": "gcma", "lore_upcountry": "upcountry", "lore_sigal": "sigal", "lore_childrens": "childrens", "lore_srt_rail": "srt_marker", "lore_srt_opening": "srt_scetv",
 "lore_srt_length": "srt_county", "lore_cafe": "cafe", "lore_unity": "unity_open", "lore_mayberry": "promise", "lore_unity_bridges": "unity_bridges",
 "lore_furman_move": "furman_marker", "lore_bell_tower": "bell_tower", "lore_furman_founding": "furman_marker", "lore_sirrine": "sirrine_stadium",
 "lore_paris_water": "paris_nrhp", "lore_paris_ccc": "paris_nrhp", "lore_paris_name": "loyalists", "lore_kgmu": "gmu", "lore_trailblazer": "trailblazer",
 "lore_tr_name": "tr", "lore_cleveland_park": "cleveland_marker", "lore_zoo": "zoo", "lore_conestee": "conestee", "lore_mcpherson": "mcpherson",
 "lore_hampton_pinckney": "hampton_pinckney", "lore_pettigru": "pettigru", "lore_earle": "earle_nrhp", "lore_vwg": "survey", "lore_west_end": "survey",
 "lore_sterling_hood": "survey", "lore_southernside": "promise", "lore_nicholtown": "survey", "lore_augusta_road": "augusta_rd", "lore_sans_souci": "sans_souci",
 "lore_brandon_hood": "brandon", "lore_haynie": "haynie",
}
FIX = {  # corrected card text (research found the old wording wrong or overstated)
 "lore_liberty_length": dict(one_liner="The bridge is about 355 feet long.", detail="The Liberty Bridge runs about 355 feet across the Falls Park gorge. Its deck curves away from the falls, so walkers look back at the cascade from above, and two 90-foot towers lean out over the river."),
 "lore_pearis": dict(one_liner="A trader set up by the falls in the late 1760s.", detail="Richard Pearis, an Irish-born Indian trader, built a home, trading post and grist mill by the Reedy River Falls in the late 1760s. A Loyalist in the Revolution, he lost everything when Patriots burned his mill and store, and he fled to the Bahamas."),
 "lore_reedy_spill": dict(detail="On June 26, 1996, a ruptured Colonial Pipeline line spilled about 960,000 gallons of diesel into the Reedy downstream of the city. It fouled 23 miles of river and killed about 35,000 fish. The river has since recovered."),
 "lore_heritage_green": dict(detail="Heritage Green gathers the Hughes Main Library, the Greenville County Museum of Art, the Upcountry History Museum, the Children's Museum of the Upstate, the Sigal Music Museum and Greenville Theatre (formerly Greenville Little Theatre) on one walkable cultural campus."),
 "lore_gcma": dict(one_liner="The world's largest public Wyeth watercolor collection.", detail="The Greenville County Museum of Art owns the world's largest public collection of watercolors by Andrew Wyeth. Its Heritage Green building opened in 1974."),
 "lore_kgmu": dict(one_liner="The busiest general aviation airport in the state.", detail="Greenville Downtown Airport opened in 1928 and calls itself the busiest general aviation airport in South Carolina, full of private planes, flight training and corporate jets. Amelia Earhart flew in during 1931."),
 "lore_textile_center": dict(one_liner="Textile Center of the South, then Textile Capital of the World.", detail="Textile Hall, built in 1917 on West Washington Street, hosted the Southern Textile Exposition until 1962 and earned Greenville the title Textile Center of the South. By 1946 the city was calling itself the Textile Capital of the World."),
 "lore_judson": dict(detail="Opened in 1912 as Westervelt Mill and soon renamed for Furman professor Charles Judson, Judson Mill ran until 2015. A $150 million conversion turned it into apartments, a concert venue, a climbing gym and offices, keeping its long brick walls and big windows."),
 "lore_monaghan": dict(detail="Monaghan Mill opened in 1901, named for the Parker cousins' grandfather's home county in Ireland. It ran for 100 years and reopened in 2006 as loft apartments. Its 1904 YMCA was the first chartered in a southern mill town."),
 "lore_poe": dict(one_liner="The mill with two smokestacks.", detail="Francis Poe opened Poe Mill in 1896, north of downtown, with a village of cottages around it. It was the only Greenville mill with two smokestacks. The mill burned in 2003, and the two stacks are all that remain."),
 "lore_shoeless_name": dict(detail="In 1908, playing for the Greenville Spinners, Jackson got blisters from new spikes and batted in his stocking feet in the next game. As he ran the bases, an opposing fan yelled “You shoeless son-of-a-gun!”, and a sportswriter made the name stick."),
 "lore_vwg": dict(one_liner="The arts district was once its own town.", detail="West Greenville was its own town from 1914 to 1948. It sat between Brandon and Woodside mills, and its founders almost named it Branwood. Today Pendleton Street's old stores hold the city's arts district of studios, galleries, cafes and murals."),
 "lore_sans_souci": dict(detail="Sans Souci, French for without worry, was the estate of Governor Benjamin F. Perry. His 1870s mansion became a country club before burning in 1927, and the neighborhood built here from 1911 took the estate's name."),
 "lore_augusta_road": dict(detail="Augusta Road has been the route toward Augusta, Georgia, since the 1830s. Around 1900 a trolley line and paving brought churches, schools and suburbs. Today its neighborhood mixes a small shopping strip with leafy streets of homes from the 1920s onward."),
 "lore_unity": dict(one_liner="A long-promised park opened in 2022.", detail="Unity Park opened in May 2022 on 60 acres beside the Reedy. It takes in Mayberry Park, built in 1925 for Black children, and the site of Meadowbrook Park, the whites-only ballpark the city built on half of Mayberry's land in 1938."),
 "lore_mayberry": dict(detail="Mayberry Park opened in Southernside in 1925, when it was the only city park for Black children. In 1938 the city leased half of it for a whites-only ballpark. In 1939 Rev. E. B. Holloway asked City Council for a new park, a promise Unity Park fulfilled in 2022."),
 "lore_unity_bridges": dict(detail="Three footbridges link the banks of the Reedy in Unity Park. Look for the 70-foot Hagins Family Bridge by Hudson Street, the 165-foot steel Auro Bridge in the middle and the 110-foot Spinks Bridge near Mayberry Street."),
 "lore_sterling_statue": dict(detail="Sterling High was Greenville County's first Black public high school. It burned in September 1967 and closed in 1970. At North Main and Washington Streets, where Sterling students held sit-ins at Woolworth's, Maria Kirby-Smith's 2006 bronze shows two students coming down the school's steps."),
 "lore_cleveland_park": dict(detail="Cleveland Park, Greenville's largest city park, grew from parkland that William Choice Cleveland gave the city in the 1920s. It runs along the Reedy River and Richland Creek southeast of downtown, with ball fields, the Greenville Zoo, the Rock Quarry Garden and the Swamp Rabbit Trail."),
 "lore_mcpherson": dict(one_liner="Greenville's oldest public park.", detail="McPherson Park, just off North Main, is Greenville's oldest public park, on land donated in 1884. It is named for John A. McPherson, who led the city's park commission. Today it has tennis courts, a playground and a free nine-hole miniature golf course."),
 "lore_hampton_pinckney": dict(detail="Hampton-Pinckney is one of Greenville's oldest residential neighborhoods. In 1977 it became the city's first National Register historic district, known for its Victorian houses and bungalows under big oaks."),
 "lore_earle": dict(detail="The Colonel Elias Earle Historic District, on Earle and James Streets north of downtown, was once part of Earle's estate. After World War I it filled with middle-class houses from about 1915 to 1930: bungalows and Colonial and Tudor Revivals on shady streets."),
 "lore_srt_rail": dict(detail="The trail follows a railroad begun in 1888 as the Carolina, Knoxville and Western and later called the Greenville and Northern. Locals nicknamed its bouncy little trains the Swamp Rabbit, and the trail kept the name."),
 "lore_srt_opening": dict(one_liner="The trail opened in 2009.", detail="The Swamp Rabbit Trail opened in 2009 as a greenway of about nine miles on the old rail bed. It has grown a lot since, and riders now roll right through downtown Travelers Rest, past its shops and cafes."),
 "lore_srt_length": dict(detail="The Prisma Health Swamp Rabbit Trail runs about 22 miles from Conestee Nature Preserve through downtown Greenville and Furman to just past Travelers Rest. Counting branches in Mauldin, Simpsonville and Fountain Inn, the county network is about 32 miles."),
 "lore_paris_water": dict(detail="In 1888 the Paris Mountain Water Company built two reservoirs and a pipeline and sent the first piped water to Greenville. Lake Placid began as Reservoir #2. The mountain lakes served the city until the state park was formed in 1935."),
 "lore_conestee": dict(detail="Lake Conestee formed behind a mill dam built about 1892. Sediment from upstream development filled most of its roughly 130 acres, and the land is now Conestee Nature Preserve, with wetlands, woods and boardwalks."),
}
SOLEMN = {"lore_greenville_eight", "lore_meadowbrook", "lore_holloway", "lore_sterling_founding"}  # read without a coin reward
NEW = [  # id, kind, key, title, one_liner, detail, source
 ("lore_falls_cottage", "landmark", "falls_park", "A Garden Club's Park", "Falls Park began as a garden club's clean-up in 1967.", "In 1967 the Carolina Foothills Garden Club began reclaiming the neglected land by the falls. Furman gave the first six acres, the club restored Falls Cottage in 1975, and a master plan followed. The $13 million Falls Park opened in September 2004.", "restoration_marker"),
 ("lore_bath_houses", "landmark", "reedy_river_falls", "Swims, Skates and Baptisms", "The falls were once the town's swimming hole.", "The falls marker remembers them as Greenville's favorite trysting place. Dams made pools for summer swimming and winter skating, ministers baptized in the river, and bath houses with separate ladies' and gents' doors charged 25 cents for a towel and soap.", "falls_marker"),
 ("lore_mcbee_mill", "landmark", "statue_vardry_mcbee", "A Wall From 1819", "One wall of McBee's brick mill still stands.", "Vardry McBee bought about 11,000 acres, most of today's downtown, in 1815. He built a brick corn mill at the falls in 1819 and a stone grist mill in 1829. One wall of the brick mill still stands in Falls Park.", "pearis_marker"),
 ("lore_wyche", "landmark", "falls_park", "Paint Shop to Pavilion", "Duke's Mayonnaise was made beside the falls.", "The Wyche Pavilion was built in 1904 as the paint shop of the Greenville Coach Factory. From 1925 Eugenia Duke made Duke's Mayonnaise in the building. It is named for Harriet and Tommy Wyche, leaders of the riverfront's restoration.", "wyche"),
 ("lore_srt_trestle", "landmark", "liberty_bridge", "The Swamp Rabbit Crossed Here", "The railroad's trestle piers are now part of a dam.", "For about a hundred years the Swamp Rabbit railroad crossed the Reedy where the Liberty Bridge now stands. The trestle came down in 1990, and its old concrete piers are now part of the dam below.", "srt_marker"),
 ("lore_westin_poinsett", "landmark", "main_street", "A 1925 Skyscraper", "The Poinsett Hotel rose 12 stories in 1925.", "The 12-story Poinsett Hotel opened in 1925 to designs by William Lee Stoddart, one of Greenville's first skyscrapers. It joined the National Register in 1982, and after a $20 million restoration reopened as the Westin Poinsett in October 2000.", "westin"),
 ("lore_poinsett_bridge", "landmark", "joel_poinsett_statue", "Poinsett Bridge, 1820", "A stone arch from 1820 carries Poinsett's name.", "Poinsett Bridge was built in 1820 on the State Road over Little Gap Creek in northern Greenville County. Its Gothic stone arch may make it the oldest bridge in South Carolina. Downtown, Zan Wells's bronze of Poinsett stands at Main and Court Streets.", "poinsett"),
 ("lore_townes_bench", "landmark", "charles_townes_statue", "An Idea on a Park Bench", "The statue sits on a bench for a reason.", "Charles Townes, born in Greenville on July 28, 1915, and a Furman graduate, said the idea for the maser came to him on a park bench in Washington, D.C. His Main Street statue shows him on a bench, marking that moment.", "townes"),
 ("lore_sigal_harpsichord", "landmark", "sigal_music_museum", "Mozart's Harpsichord", "A harpsichord the young Mozart played lives here.", "The Sigal Music Museum, in a 1930 Coca-Cola bottling building leased from the county for $1 a year, owns a 1761 Kirkman harpsichord that George III gave Queen Charlotte. The boy Mozart played it for the royal family.", "sigal"),
 ("lore_earhart", "landmark", "kgmu_downtown_airport", "Amelia Earhart Landed Here", "The downtown airport hosted Amelia Earhart in 1931.", "Greenville Downtown Airport opened in 1928, got its first airmail in 1930 and hosted Amelia Earhart from November 12 to 14, 1931. During World War II it was an Army Air Corps glider base.", "gmu"),
 ("lore_greenville_eight", "landmark", "hughes_main_library", "The Greenville Eight", "A 1960 sit-in opened the city's libraries to everyone.", "On July 16, 1960, eight young Black people, among them Jesse Jackson, sat in at the whites-only main library on North Main Street and were arrested. The city closed its libraries rather than integrate, then reopened them integrated on September 19, 1960.", "greenville8"),
 ("lore_sterling_founding", "landmark", "sterling_high_statue", "Sterling, 1896", "Founded as Greenville Academy in 1896.", "Rev. D. M. Minus founded the school in 1896 as Greenville Academy; it was renamed Sterling Industrial College and in 1929 became the county's first Black public high school. Jesse Jackson graduated in 1959. It burned in 1967 and closed in 1970.", "sterling"),
 ("lore_meadowbrook", "landmark", "unity_park", "Meadowbrook", "A whites-only ballpark was built on Mayberry's land.", "In 1938 the city leased about half of Mayberry Park's land for Meadowbrook Park, a stadium for an all-white minor-league team, and Black fans were barred from its stands. The Black Spinners played there on off nights. The ballpark burned in 1972.", "meadowbrook"),
 ("lore_holloway", "landmark", "unity_park", "A Promise Fulfilled", "In 1939 a mail carrier asked for a park.", "In 1939 Rev. E. B. Holloway, Greenville's first Black mail carrier, petitioned City Council to replace the land taken from Mayberry Park: “Give us a park.” The city agreed but did not build one until Unity Park, whose mural reads “A Promise Fulfilled.”", "promise"),
 ("lore_honor_tower", "landmark", "unity_park_observation_tower", "125 Feet Up", "Honor Tower opened in November 2025.", "The Wong Honor Tower opened in Unity Park in November 2025 to honor veterans and first responders. It is 125 feet tall, about ten stories, with 176 steps or a glass elevator to the top.", "honor_tower"),
 ("lore_wetland_1933", "landmark", "unity_park_bridge", "The River's Old Path", "The wetland traces the Reedy's channel before 1933.", "The restored wetland on Unity Park's northern edge marks the Reedy River's original course before it was diverted in 1933. More than 95 percent of the park lies in the river's 100-year floodplain.", "wetland"),
 ("lore_old_college", "landmark", "furman_bell_tower", "Old College", "Furman's first building stands behind the tower.", "Old College, the two-room frame building of 1851 that was Furman's first in Greenville, is the last piece of the downtown campus. It now stands just behind the bell tower, and the 60-bell carillon can be played from a keyboard inside.", "old_college"),
 ("lore_furman_lake", "landmark", "furman_lake", "A Lake From the 1950s", "Furman Lake was dug for the new campus.", "Furman Lake, also called Swan Lake, is a 28-acre man-made lake formed in the mid-1950s by damming a small tributary of the Reedy. A Japanese garden, a replica of Thoreau's cabin and a rose garden from 1961 sit around it.", "furman_lake"),
 ("lore_paris_lakes", "landmark", "paris_mountain_state_park", "Four Mountain Lakes", "The park has four lakes and about 1,700 acres.", "Paris Mountain State Park covers about 1,700 acres and holds four lakes: Placid, Mountain, Buckhorn and North Lake. Civilian Conservation Corps camp S-90 built its stone bathhouse and dam; the camp closed in September 1940.", "paris_nrhp"),
 ("lore_srt_corridor", "landmark", "swamp_rabbit_cafe", "Bought for $1.3 Million", "The county bought the old rail line in 1999.", "After the last freight trains stopped, Greenville County voted on June 1, 1999, to buy 15 miles of the old Swamp Rabbit corridor for $1.3 million. Upstate Forever helped save it through rail-banking, and the trail opened in 2009.", "srt_history"),
 ("lore_tr_depots", "landmark", "travelers_rest_depot", "Two Stations", "Travelers Rest once had two railroad stations.", "When the railroad reached Travelers Rest, neighbors in the upper and lower parts of town each wanted the station, so two were built. The town had grown up as a stop for drovers on the Buncombe Road.", "tr"),
 ("lore_sirrine_engineer", "landmark", "sirrine_stadium", "The Engineer of Mills", "J. E. Sirrine's firm built 64 mills by 1920.", "Joseph Emory Sirrine came to Greenville as resident engineer on the Poe and American Spinning mills and opened his own firm in 1903. By 1920 it had engineered 64 mills and 1,600 village houses. He also designed Textile Hall.", "sirrine"),
 ("lore_trolley", "landmark", "poe_mill", "The Trolley to Poe Mill", "The first electric trolley ran here in 1901.", "Greenville's first electric trolley ran on January 11, 1901, from Main and Washington Streets to Poe Mill. Buses replaced the streetcars from about 1924, and the city named its bus system Greenlink in 2007.", "trolley"),
 ("lore_hampton_station", "landmark", "hampton_station", "Cotton Warehouses", "Hampton Station was built to store cotton.", "Hampton Station reuses cotton warehouses built around 1919, during Greenville's textile boom, on the Swamp Rabbit Trail. It opened as a dining and shopping stop in 2016.", "hampton_station"),
 ("lore_american_spinning", "landmark", "american_spinning_mill", "American Spinning", "A mill that ran from the 1890s to 1990.", "Oscar H. Sampson built the Sampson Mill here in 1894 and then the larger American Spinning Company mill across the street, which ran until 1990.", "mills_mill"),
 ("lore_woodside", "landmark", "woodside_mill", "Largest Under One Roof", "By 1912 Woodside was America's largest mill under one roof.", "Former grocer John T. Woodside opened Woodside Mill in 1902 with 11,000 spindles. By 1912 it had 112,000, the largest complete cotton mill under one roof in America. It reopened as lofts in 2021.", "woodside"),
 ("lore_dunean", "landmark", "dunean_mill", "The All-Electric Mill", "Dunean was the South's first all-electric mill.", "Dunean Mills, organized in 1911 by Ellison Adger Smyth and named for his family's ancestral linen mill in Ireland, was the first all-electric mill and village in the South. Its 1919 YWCA was the first in any South Carolina mill village.", "dunean"),
 ("lore_rock_quarry", "park", "Cleveland Park", "The Rock Quarry Garden", "An old quarry became a sunken garden.", "Cleveland Park's Rock Quarry Garden began as a stone quarry. In the 1930s the Greenville Garden Club rehabilitated it into the sunken garden of rock walls, water and shade that you can walk through today.", "survey"),
]
DIALOGUE_FIX = {
 ("otis_greer", "mill"): "Start with the mills. Textile Hall made Greenville the Textile Center of the South, and by 1946 the city called itself the Textile Capital of the World.",
 ("elena_rivera", "park"): "Unity Park has it all: the tower, the bridges, the playground. It joined old Mayberry Park, built in 1925 for Black children, with the land of the old Meadowbrook ballpark.",
}
# Sourced "history" branches for fictional side-quest neighbors: npc -> (choice, line, back node).
HISTORY = {
 "dale_whitlock": ("Was Judson always called Judson?", "Started out as Westervelt Mill, 1912. New president renamed it for Charles Judson, his old Furman math professor. And Judson was the first village around here to sell the houses to the folks living in them."),
 "nico_vance": ("What's special about these walls?", "Fluor Field's walls used half a million bricks saved from local mills. I like to think every one of them heard a loom."),
 "hollis_kemp": ("Has the river always been this alive?", "Not always. In 1996 a pipeline spill put diesel in the Reedy downstream and killed about 35,000 fish. It came back. That's why every heron feels like good news."),
 "grace_holloway": ("What story does the library have?", "July 16, 1960. Eight young Black people, Jesse Jackson among them, sat in at the whites-only main library and were arrested. That September the libraries reopened to everyone. I never shelve a book without remembering it."),
 "tasha_grier": ("How old is transit here?", "Electric trolleys ran from Main and Washington out to Poe Mill starting in 1901. Buses came in the 1920s, and we've been Greenlink since 2007."),
 "carla_ayers": ("Why are there lakes up here?", "They were the city's water supply. The Paris Mountain Water Company piped the first water down to Greenville in 1888. Lake Placid started life as Reservoir Number 2."),
 "frank_duckett": ("Has this lake always been here?", "Nope. They dug it in the mid-1950s for the new campus. Twenty-eight acres. Bartholomew's had it to himself ever since."),
 "ted_albright": ("Who owns the trail?", "The county bought fifteen miles of the old rail line in 1999 for $1.3 million. Best money Greenville ever spent, if you ask me."),
 "ray_mabry": ("What's this mountain, really?", "A monadnock. One lone mountain standing up out of flat Piedmont. Makes for honest climbing."),
 "sofia_marsh": ("What's Sirrine's story?", "First game here was Halloween 1936, Furman over Davidson, fourteen to thirteen. Furman played forty-five seasons in this bowl."),
 "nan_whitaker": ("Who was the park named for?", "Ella Mae Logan Park sits in Haynie-Sirrine, one of our oldest Black neighborhoods; families started buying lots there in 1887. Jesse Jackson grew up just over on Haynie Street."),
 "tomas_ruiz": ("Why does the Village feel different?", "Because it was its own town! West Greenville, 1914 to 1948. They almost called it Branwood, since it sat between Brandon and Woodside mills."),
 "earl_maddox": ("Who's landed here?", "Amelia Earhart, November 1931. This field opened in 1928. I've only been around for the second half."),
 "odessa_pike": ("How long has the market been here?", "Since April 2003, over on Court Street. We moved right onto Main in 2007, and Saturdays haven't been the same since."),
 "bev_tolliver": ("Why 'Travelers Rest'?", "Drovers on the Buncombe Road stopped here every fall on the way to the mountains. When the railroad came, the two ends of town fought over the depot, so we got two."),
 "walt_pruitt": ("What was here before the park?", "Mayberry Park, from 1925, for Black children. In 1938 the city leased half of it for a whites-only ballpark. Unity Park finally put it back together."),
 "elena_rivera": ("Is the tower new?", "Brand new. Honor Tower opened in November 2025. Hundred twenty-five feet. The kids took the 176 steps; I took the elevator."),
 "marcus_bell": ("Why's that wall so big?", "The ballpark copies Fenway! Thirty-foot wall in left, a hand-turned scoreboard and even a Pesky's Pole."),
 "priya_natarajan": ("What's the exam about?", "Local history! Did you know Furman started in Edgefield in 1826 and only came to Greenville in 1851? Second question's about the trolley. I'm doomed."),
 "ana_beltran": ("Where's the best place to rest?", "Falls Park. The Garden Club started cleaning up that riverbank in 1967, long before anyone called it a park. Rest there and thank them."),
 "gus_petrakis": ("Why are the paths so smooth?", "Almost all of Unity Park is floodplain. They terraced the banks so the river can spread out. The paths? Butter."),
 "june_okafor": ("How long has the cafe been here?", "Since 2011. Mary and Jac started it to sell food from Upstate farms right on the trail."),
 "lena_sorensen": ("Was this always a small airport?", "It was Greenville's main airport until 1962. Gliders trained here in the war. Now we're the busiest general aviation field in the state."),
 "benji_tran": ("Fastest way across downtown?", "Main Street, ever since they cut it to two lanes in 1979 and planted all those trees. Slow cars, wide sidewalks, happy couriers."),
 "sam_hartsell": ("Anything about the bell tower?", "Furman's tower is a copy of the 1854 one on Old Main downtown. Old College, their first building here, stands right behind it."),
}
# World-mission neighbors already have a "connection" node: enrich it (no new nodes or effects).
CONNECTION = {
 "mira_sutton": "Devon is drawing a welcome map by the main park path. Your field notes will give that map a river story: this wetland traces where the Reedy ran before 1933.",
 "devon_pratt": "Mira knows the river, Nell knows the garden walks, and Kit is always making something. And this land has a story: Mayberry Park, 1925, finally made whole in 2022. A map gets better when more people write on it.",
 "nell_calder": "Devon's Unity map convinced me to stop writing directions like ‘past that tree you know.’ Even the quarry garden has a name now: the Garden Club made it from an old quarry in the 1930s.",
 "kit_morales": "Artisphere has brought people downtown to share art since 2005. And the West End was built around an 1853 railroad stop. I like carrying that make-it-together spirit into an ordinary afternoon.",
 "ravi_mercer": "Hampton sits by a Swamp Rabbit Trail spur, in cotton warehouses from about 1919. The good part of a relay is seeing how much you can connect with a short ride and a few people willing to help.",
 "ellis_cho": "The original tower crowned Old Main downtown in 1854. This lakeside replica was dedicated in 1965, and Old College, from 1851, stands right behind it. That's a good journey for a very short postcard.",
}

# --- build ---------------------------------------------------------------------------------------
raw = read("game/data/content/quests.json")
quests = {q["id"]: q for q in raw["quests"]}
for qid, steps in LORE.items():
    q = quests[qid]
    for i, n in steps.items():
        assert i < len(q["steps"]), (qid, i)
        q["steps"][i]["lore"] = n
for qid, t in TEXT.items():
    q = quests[qid]
    for k in ("intro", "description"):
        if k in t: q[k] = t[k]
    if "outro_replace" in t: q["outro"] = q["outro"].replace(*t["outro_replace"])
    for i, fields in t.get("steps", {}).items(): q["steps"][i].update(fields)
    for i, cps in t.get("checkpoints", {}).items():
        for j, text in cps.items(): q["steps"][i]["checkpoints"][j]["note"] = text

lore = read("game/data/content/lore.json")
for cat in ("plaque", "university", "museum", "city site", "county site", "state park site", "widely known"):
    if cat not in lore["source_notes"]: lore["source_notes"].append(cat)
by = {c["id"]: c for c in lore["cards"]}
for cid, fix in FIX.items(): by[cid].update(fix)
for cid, src in CARD_SRC.items():
    url, title, cat = S[src]
    by[cid].update(url=url, source_title=title)
for cid, kind, key, title, one, detail, src in NEW:
    url, stitle, cat = S[src]
    card = dict(id=cid, key=key, kind=kind, title=title, one_liner=one, detail=detail, source_note=cat, url=url, source_title=stitle, added="b32")
    if cid in SOLEMN: card["solemn"] = True
    if cid in by: by[cid].update(card)
    else: lore["cards"].append(card); by[cid] = card
missing = [c["id"] for c in lore["cards"] if not c.get("url")]
assert not missing, missing
for qid, steps in LORE.items():
    for i, n in steps.items():
        for cid in n["cards"]: assert cid in by, (qid, i, cid)

dialogue = read("game/data/content/dialogue.json")
for (npc, node), text in DIALOGUE_FIX.items():
    if text: dialogue[npc]["nodes"][node]["text"] = text
for t in dialogue.values():
    for nd in t["nodes"].values():
        nd["text"] = nd["text"].replace("Spinx Bridge", "Spinks Bridge")
for npc, (choice, line) in HISTORY.items():
    t = dialogue[npc]
    nodes = t["nodes"]
    start = nodes[t["start"]]
    nodes["history"] = {"text": line, "choices": [{"text": "Thanks for telling me.", "next": t["start"]}], "effects": []}
    host = start if not any(c.get("next") == "history" for n in nodes.values() for c in n["choices"]) else None
    if host is not None:
        target = start if len(start["choices"]) < 3 else next(n for k, n in nodes.items() if k not in (t["start"], "history") and len(n["choices"]) < 3)
        target["choices"].insert(len(target["choices"]) - (1 if len(target["choices"]) > 1 else 0), {"text": choice, "next": "history"})
    assert len(nodes) <= 9, (npc, len(nodes))
for npc, text in CONNECTION.items(): dialogue[npc]["nodes"]["connection"]["text"] = text

# NPCs: text fields only, re-read right before writing.
npcs = read("game/data/content/npcs.json")
for n in npcs["npcs"]:
    n["greetings"] = [g.replace("Spinx Bridge", "Spinks Bridge") for g in n["greetings"]]

for source, native, value in [
    ("data/activities/quests.json", "game/data/content/quests.json", raw),
    ("data/activities/lore.json", "game/data/content/lore.json", lore),
    ("data/npc/dialogue.json", "game/data/content/dialogue.json", dialogue)]:
    write(source, value); write(native, value)
fresh = read("game/data/content/npcs.json")
for n in fresh["npcs"]:
    new = next(x for x in npcs["npcs"] if x["id"] == n["id"])
    n["greetings"] = new["greetings"]
write("data/npc/npcs.json", fresh); write("game/data/content/npcs.json", fresh)

steps = [(q["id"], i) for q in raw["quests"] for i, s in enumerate(q["steps"])]
taught = sum(1 for q in raw["quests"] for s in q["steps"] if "lore" in s)
print(f"b32 lore: {taught}/{len(steps)} steps teach a sourced fact; {len(lore['cards'])} cards ({sum(1 for c in lore['cards'] if c.get('added') == 'b32')} new); {len(HISTORY)} history branches")
