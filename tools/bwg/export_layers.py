#!/usr/bin/env python3
"""Export game layers from the Bike Walk Greenville prod DB (sql:bwg, READ ONLY)
to data/geo/<layer>.geojson, WGS84, clipped to the world bounds.

    python3 tools/bwg/export_layers.py [layer ...]     # default: all layers
"""
import ast, json, sys
from decimal import Decimal
from pathlib import Path

import meerschaum as mrsm
from meerschaum.connectors import get_connector

sa = mrsm.attempt_import('sqlalchemy')  # ponytail: mrsm's own venv has sqlalchemy, system python doesn't

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'data' / 'geo'
PLUGIN = Path('/home/bmeares/projects/bikewalkgreenville/plugins/map-layers.py')
W, S, E, N = -82.50, 34.78, -82.30, 34.98  # docs/DESIGN.md world bounds
ENV = f'ST_MakeEnvelope({W},{S},{E},{N},4326)'


def ro(keys='sql:bwg'):
    """A connection whose every transaction is READ ONLY (the server enforces it)."""
    c = get_connector(keys).engine.connect()
    c.execute(sa.text('SET SESSION CHARACTERISTICS AS TRANSACTION READ ONLY'))
    c.execute(sa.text("SET statement_timeout = '600s'"))
    c.commit()
    assert c.execute(sa.text('SHOW transaction_read_only')).scalar() == 'on'
    return c


def q(table, srid, props, where='TRUE', geom='geometry'):
    """SQL for one source: bbox prefilter in the native SRID (index-friendly),
    transform to 4326, clip only what crosses the edge, GeoJSON at 6 dp (~0.1 m)."""
    # ponytail: 1 ft simplify on the feet-based sources; county/city polygons are over-digitized
    # (buildings were 46 MB unsimplified). Invisible at game scale.
    g = geom if srid == 4326 else f'ST_Transform(ST_SimplifyPreserveTopology({geom}, 1.0), 4326)'
    pad = 0.01 if srid == 4326 else 3000  # degrees or feet; both native SRIDs here are ft
    return f'''
    SELECT ST_AsGeoJSON(CASE WHEN ST_CoveredBy(g, {ENV}) THEN g
                             ELSE ST_Intersection(ST_MakeValid(g), {ENV}) END, 6) AS gj, *
    FROM (SELECT {g} AS g, {props} FROM {table}
          WHERE {geom} && ST_Expand(ST_Transform({ENV}, {srid}), {pad}) AND {where}) s
    WHERE ST_Intersects(g, {ENV})'''


def latlon(table, props, where='TRUE'):
    return q(table, 4326, props, where, geom='ST_SetSRID(ST_MakePoint(lon, lat), 4326)')


def plugin_list(name):
    """Curated lists straight out of map-layers.py without importing the plugin."""
    tree = ast.parse(PLUGIN.read_text())
    for node in tree.body:
        if isinstance(node, (ast.Assign, ast.AnnAssign)):
            tgt = node.targets[0] if isinstance(node, ast.Assign) else node.target
            if getattr(tgt, 'id', None) == name:
                return ast.literal_eval(node.value)
    raise KeyError(name)


def points(name):
    return [{'type': 'Feature', 'geometry': {'type': 'Point', 'coordinates': [p['lon'], p['lat']]},
             'properties': {k: v for k, v in p.items() if k not in ('lat', 'lon')} | {'source': 'map-layers.py'}}
            for p in plugin_list(name) if W <= p['lon'] <= E and S <= p['lat'] <= N]


OWNER = '''CASE SPLIT_PART(REPLACE("Name", ' I ', ' | '), ' | ', 1)
  WHEN 'Greenville County' THEN 'Greenville County Parks, Recreation & Tourism'
  WHEN 'Greenville County & ReWa' THEN 'Greenville County Parks, Recreation & Tourism'
  ELSE SPLIT_PART(REPLACE("Name", ' I ', ' | '), ' | ', 1) END'''

# DB polygon name -> the iconic neighborhood it is (checked by centroid against the real place).
# ponytail: county "WOODSIDE MILLS" plat sits at 34.804,-82.358, 8 km from Woodside Mill; not mapped.
ICONIC_NAMES = {  # SQL LIKE pattern -> iconic name, first match wins
    'WEST END': 'West End', 'HAYNIE-SIRRINE': 'Haynie-Sirrine', 'NICHOLTOWN': 'Nicholtown',
    'SOUTHERNSIDE': 'Southernside', 'WEST GREENVILLE': 'Village of West Greenville', 'STERLING': 'Sterling',
    'GREENLINE-SPARTANBURG': 'Greenline-Spartanburg',
    'OVERBROOK': 'Overbrook', 'ALTA VISTA': 'Alta Vista', 'SANS SOUCI': 'Sans Souci', 'DUNEAN': 'Dunean',
    'JUDSON MILLS VILLAGE': 'Judson', 'ABNEY MILLS - BRANDON': 'Brandon', 'POE MILL': 'Poe',
    'MONAGHAN': 'Monaghan', 'VICTOR-MONAGHAN': 'Monaghan', 'CLEVELAND FOREST': 'Cleveland Forest',
    '%VERDAE%': 'Verdae', '%HOLLINGSWORTH%': 'Hollingsworth Park', 'BOTANY WOODS': 'Botany Woods',
    'GOWER ESTATES': 'Gower Estates', '%PARKINS MILL%': 'Parkins Mill', 'CHANTICLEER%': 'Chanticleer',
    'EASTOVER': 'Eastover', 'CROFTSTONE%': 'Croftstone', 'MONTEBELLO': 'Montebello',
    '%CHERRYDALE%': 'Cherrydale', 'GREEN VALLEY ESTATES': 'Green Valley', 'MILLS MILL': 'Mills Mill',
}
ICONIC = 'CASE ' + ' '.join(f"WHEN \"NAME\" LIKE '{k}' THEN '{v}'" for k, v in ICONIC_NAMES.items()) + ' END'
ICONIC_ALL = ['Hampton-Pinckney', 'West End', 'Haynie-Sirrine', 'North Main', 'Overbrook', 'Augusta Road',
              'Alta Vista', 'Pettigru', 'Earle Street', 'Nicholtown', 'Southernside', 'Sans Souci', 'Dunean',
              'Judson', 'Woodside', 'Brandon', 'Poe', 'Monaghan', 'Village of West Greenville', 'Travelers Rest',
              'Cleveland Forest', 'Cleveland Park', 'Verdae', 'Hollingsworth Park', 'Botany Woods', 'Gower Estates',
              'Parkins Mill', 'Chanticleer', 'Eastover', 'Park Avenue', 'Croftstone', 'Montebello', 'Cherrydale',
              'Green Valley', 'Berea', 'Welcome', 'Sterling', 'Greenline-Spartanburg', 'Mills Mill',
              'American Spinning', 'Furman']

# Parks: points (none today, but handled) become a 40 m (131.2 ft) buffer; both park SRIDs are feet.
PARK_GEOM = "CASE WHEN GeometryType(geometry) LIKE '%POINT' THEN ST_Buffer(geometry, 131.2) ELSE geometry END"
HA = f'ST_Area({PARK_GEOM}) / 107639.1'  # ft2 -> ha
PARK_COMMON = f'''CASE WHEN GeometryType(geometry) LIKE '%POINT' THEN 'point_buffer' ELSE 'polygon' END AS geometry,
    ROUND(({HA})::numeric, 3) AS area_ha,
    CASE WHEN {HA} < 0.6 THEN 'pocket' WHEN {HA} < 4 THEN 'neighborhood' WHEN {HA} < 20 THEN 'community'
         ELSE 'regional' END AS park_class'''
PARK_OWNER = '''CASE WHEN "REC_DIST" ~* 'STATE|^SC DEPARTMENT' THEN 'state' WHEN "REC_DIST" ~* 'CITY OF GREENVILLE' THEN 'city'
    WHEN "REC_DIST" ~* 'GREENVILLE COUNTY' THEN 'county' ELSE 'other' END'''
AMENITIES = ', '.join(f'''("AMENITY" ~* '{rx}') AS {k}''' for k, rx in {
    'playground': 'PLAYGROUND', 'shelter': 'SHELTER|PAVILION', 'restroom': 'RESTROOM|BATHROOM',
    'trail': 'TRAIL|PATH', 'dog_park': 'DOG', 'splash_pad': 'SPLASH|SPRAY',
    'ball_field': 'BASEBALL|SOFTBALL|BALL ?FIELD|ATHLETIC|FOOTBALL|SOCCER', 'tennis': 'TENNIS',
    'basketball': 'BA?SKETBALL|BAKETBALL'}.items())

def trail_counters():
    """Current Swamp Rabbit Analytics counter sites (sql:sra, read only): one point per site at the mean of its
    currently deployed devices. No raw counts, no device ids, nothing personal."""
    import math
    c = ro('sql:sra')
    rows = c.execute(sa.text('''
        WITH cur AS (SELECT DISTINCT ON (id) id, site_id, start_time FROM satellite_site_intervals
                     WHERE end_time IS NULL OR end_time > now() ORDER BY id, start_time DESC),
        daily AS (SELECT site_id, date_trunc('day', time) d, SUM(cyclist + pedestrian) t
                  FROM classifications_hourly_deduped WHERE time > now() - interval '30 days' GROUP BY 1, 2)
        SELECT st.id AS site_id, st.name, AVG(s.lat::float8) AS lat, AVG(s.lon::float8) AS lon,
               ARRAY_AGG(s.heading::float8 ORDER BY s.heading::float8) AS headings,
               MIN(cur.start_time)::date AS install_date,
               (SELECT ROUND(AVG(t)) FROM daily WHERE daily.site_id = st.id) AS daily_avg,
               (SELECT COUNT(*) FROM daily WHERE daily.site_id = st.id) AS days_counted
        FROM cur JOIN satellites s USING (id) JOIN sites st ON st.id = cur.site_id
        GROUP BY st.id, st.name ORDER BY st.id''')).mappings().all()
    feats = []
    for r in rows:
        if not (W <= r['lon'] <= E and S <= r['lat'] <= N):
            continue
        hs = [h for h in r['headings'] if h is not None]
        # ponytail: one heading per site = circular mean of its counters; per-counter values stay in `headings`
        mean = math.degrees(math.atan2(sum(math.sin(math.radians(h)) for h in hs),
                                       sum(math.cos(math.radians(h)) for h in hs))) % 360 if hs else None
        feats.append({'type': 'Feature', 'geometry': {'type': 'Point', 'coordinates': [round(r['lon'], 6), round(r['lat'], 6)]},
                      'properties': {'site_id': r['site_id'], 'name': r['name'], 'lat': round(r['lat'], 6),
                                     'lon': round(r['lon'], 6), 'heading': None if mean is None else round(mean, 1),
                                     'headings': hs, 'n_counters': len(r['headings']),
                                     'install_date': r['install_date'].isoformat() if r['install_date'] else None,
                                     'daily_avg': clean(r['daily_avg']) if r['days_counted'] else None,
                                     'days_counted': r['days_counted'], 'source': 'sql:sra'}})
    return feats


# layer -> list of SQL sources (features concatenated) or a callable returning features.
LAYERS = {
    'srt_segments': [q('"SRT".segments', 4326, f'''"Name" AS name, {OWNER} AS owner,
        SPLIT_PART(REPLACE("Name", ' I ', ' | '), ' | ', 2) AS segment,
        SUBSTRING("Name" FROM '(Green|Blue|Orange|Gold) Line') AS line''')],
    'srt_official': [q('gcgis."PRISMA Health Swamp Rabbit Trail"', 6570,
        '"NAME" AS name, "LOCATION" AS location, "SECTION" AS section, "FACILITYID" AS facility_id')],
    'trails': [
        q('city."Trails"', 3361, '''"TRAIL_NAME" AS name, "SYSTEM_NAM" AS system_name,
            "TRAIL_TYPE" AS trail_type, "STATUS" AS status, 'city.Trails' AS source'''),
        q('city."ApprovedTrails"', 3361, '''"TRAIL_NAM" AS name, "SYSTEM_NAM" AS system_name,
            "TRAIL_TYPE" AS trail_type, "STATUS" AS status, notes, 'city.ApprovedTrails' AS source'''),
    ],
    # ponytail: city rows duplicate county rows inside city limits; importer filters on `source`.
    'streets': [
        q('county."TRA_STREETCL"', 6570, '''"LABEL" AS name, "RDCLASS" AS road_class, "SPEED" AS speed_mph,
            "ONEWAY" AS one_way, "ROADNUM" AS road_num, "FACILITYID" AS facility_id, 'county' AS source'''),
        q('city."Streets"', 3361, '''"ST_LABEL" AS name, "RDCLASS" AS road_class, "SPEED" AS speed_mph,
            "SURTYPE" AS surface, "WIDTH" AS width_ft, "FACILITYID" AS facility_id, 'city' AS source'''),
    ],
    'osm_paths': [q('"MapLayers".osm_paths', 4326,
        'way_id, name, highway, street, tunnel, tags_json::json AS tags')],
    'custom_paths': lambda: [{'type': 'Feature', 'geometry': {'type': 'LineString', 'coordinates': p['coords']},
                              'properties': {'name': p['name'], 'note': p.get('note'), 'source': 'map-layers.py'}}
                             for p in plugin_list('CUSTOM_PATHS')],
    'bike_lanes': [q('city."BicycleInfrastructure"', 3361,
        '"STATUS" AS status, "BIKE_TYPE" AS bike_type, "STREET_NAM" AS street_name')],
    'sidewalks': [
        q('county.sidewalks', 6570, '''"ROADNAME" AS street_name, "TYPE" AS type, "LOCATION" AS location,
            'county' AS source'''),
        q('city."Sidewalks"', 3361, '''"STREET_NAM" AS street_name, "MATERIAL" AS material, "WIDTH" AS width_ft,
            "SIDE_OF_ST" AS side, 'city' AS source'''),
    ],
    'transit_routes': [q('transit.route_shapes', 4326, 'shape_id, route_id, short_name, long_name, color')],
    'transit_stops': [q('transit.stops', 4326, 'stop_id, name, routes')],
    'bike_parking': [
        latlon('"BikeParking".parking_locations', "id, name, capacity, address, 'rack' AS kind"),
        latlon('"BikeParking".repair_stations', "id, name, capacity, address, 'repair_station' AS kind"),
    ],
    # Primary street light source: raw Duke Energy lighting map API rows (plugins/duke.py). The API
    # has no fixture/lamp/wattage/height/mount fields; Lighting_Type is the street/parking/area flag.
    # ponytail: overlapping fetch tiles stored ~5% duplicate (pole, light) pairs; DISTINCT ON drops them.
    'duke_lighting': [q(f'''(SELECT DISTINCT ON ("Pole_Location_Id", "Street_Light_Id") * FROM duke.lighting
            WHERE "Latitude" BETWEEN {S} AND {N} AND "Longitude" BETWEEN {W} AND {E}
              AND "Deleted_Ind" IS DISTINCT FROM '1'
            ORDER BY "Pole_Location_Id", "Street_Light_Id") d''', 4326,
        '''"Pole_Location_Id" AS pole_id, "Street_Light_Id" AS light_id, "Lighting_Type" AS lighting_type,
            ("Duke_Owned" = '1') AS duke_owned, "Status" AS status, "WO_Status" AS work_order_status,
            "Adhoc" AS adhoc''',
        geom='ST_SetSRID(ST_MakePoint("Longitude"::float8, "Latitude"::float8), 4326)')],
    'parking': [
        q('county."PLN_PARKING"', 6570, '''"FEAT_CODE" AS feat_code,
            CASE "FEAT_CODE" WHEN 880 THEN 'lot' ELSE 'other' END AS kind, 'county' AS source'''),
        q('"Parking".parking_facilities_greenville', 3361, '''"FAC_LABEL" AS name, "HEIGHT" AS height_ft,
            'garage' AS kind, 'city' AS source'''),
    ],
    'bcycle_stations': [latlon('"BCycle".stations', 'id, name, address, rental_uri')],
    'landmarks': lambda: points('LANDMARKS'),
    'trail_counters': trail_counters,
    'businesses': lambda: points('BIKE_BUSINESSES'),
    'boundaries': [
        q('"Boundaries".boundaries', 6570, '''"Municipality Name" AS name, 'municipality' AS kind'''),
        q('city."CityLimits"', 3361, "'City of Greenville' AS name, 'city_limits' AS kind"),
        q('city."SpecialEmphasisNeighborhoods"', 3361, "\"NAME\" AS name, 'neighborhood' AS kind"),
    ],
    # No neighborhood/historic-district table exists (tiger.* is empty); these are the real polygons.
    # County plats are dissolved per name; `iconic` tags the ones that ARE the named place.
    # Iconic places with no polygon anywhere live in the hand-drawn neighborhoods_manual.geojson.
    'neighborhoods': [
        q('city."SpecialEmphasisNeighborhoods"', 3361, f'''"NAME" AS name, {ICONIC} AS iconic,
            'neighborhood' AS kind, 'city.SpecialEmphasisNeighborhoods' AS source'''),
        q(f'''(SELECT "SUBDIV" AS "NAME", MIN("COMMUNITY") AS community, ST_Union(ST_MakeValid(geometry)) AS geometry
              FROM county."CAD_SUBDIV" WHERE "SUBDIV" IS NOT NULL
               AND geometry && ST_Transform(ST_Expand({ENV}, 0.01), 6570)
              GROUP BY "SUBDIV") d''', 6570, f'''"NAME" AS name, {ICONIC} AS iconic,
            'subdivision' AS kind, 'county.CAD_SUBDIV' AS source'''),
        q('"Boundaries".boundaries', 6570, f'''"Municipality Name" AS name, 'Travelers Rest' AS iconic,
            'municipality' AS kind, 'Boundaries.boundaries' AS source''', where='''"Municipality Name" = 'Travelers Rest\''''),
    ],
    'zoning': [
        q('county."ZON_ZONING"', 6570, "\"ZONING\" AS zoning, 'county' AS source"),
        q('city."Zoning"', 3361, "\"ZONING\" AS zoning, 'city' AS source"),
    ],
    # ponytail: county footprints cover everything; city ones only add names, so keep just the named ones.
    'buildings': [
        q('county."PLN_BUILD_P"', 6570, '''"FEAT_CODE" AS feat_code, "BUILDHGT" AS height_ft,
            "BASEELEV" AS base_elev_ft, "TOPELEV" AS top_elev_ft, 'county' AS source'''),
        q('city."BuildingFootprints"', 3361, '''"FAC_LABEL" AS name, "HEIGHT" AS height_ft,
            "FEATCODE" AS feat_code, 'city' AS source''', where='"FAC_LABEL" IS NOT NULL'),
    ],
    'water': [
        q('county."PLN_HYDRO_L"', 6570, "\"NAME\" AS name, \"FEAT_CODE\" AS feat_code, 'line' AS kind"),
        q('county."PLN_HYDRO_P"', 6570, "\"NAME\" AS name, \"FEAT_CODE\" AS feat_code, 'area' AS kind"),
    ],
    # Park Finder: every county POI_PARK row (amenities, managing agency) and every city.Parks row.
    # County rows carry the name of their best-overlapping city polygon; dedupe_parks() decides whether
    # that is the same park and merges.
    'parks': [
        q('''(SELECT p.*, c."NAME" AS city_name FROM county."POI_PARK" p LEFT JOIN LATERAL (
                SELECT "NAME" FROM city."Parks" c WHERE ST_Intersects(ST_Transform(c.geometry, 6570), p.geometry)
                ORDER BY ST_Area(ST_Intersection(ST_MakeValid(ST_Transform(c.geometry, 6570)),
                                                 ST_MakeValid(p.geometry))) DESC
                LIMIT 1) c ON TRUE) d''', 6570, f'''"NAME" AS name, city_name, {PARK_OWNER} AS owner,
            {PARK_COMMON}, "AMENITY" AS amenities, {AMENITIES}, 'county.POI_PARK' AS source''', geom=PARK_GEOM),
        q('city."Parks"', 3361, f'''"NAME" AS name, 'city' AS owner, {PARK_COMMON}, 'city.Parks' AS source''',
          geom=PARK_GEOM),
    ],
    'airport': [q('county."TRA_AIRPORT"', 6570, '"NAME" AS name, "NAME2" AS name2')],
    'railroads': [q('county."TRA_RAILROAD"', 6570, "'county' AS source")],
}
REQUIRED = [k for k in LAYERS if k not in ('custom_paths', 'airport', 'railroads')]


def clean(v):
    if isinstance(v, Decimal):
        return float(v)
    if hasattr(v, 'isoformat'):
        return v.isoformat()
    return v


def walk(c):
    if isinstance(c[0], (int, float)):
        yield c
    else:
        for x in c:
            yield from walk(x)


def park_name(n):
    """Stable display name: drop the county's truncated ' | ...' suffixes, title-case ALL-CAPS names,
    keep Mc capitals (McKoy) and lowercase the small joining words."""
    import re
    n = (n or '').split(' | ')[0].strip()
    if n.isupper():
        n = ' '.join(w if i == 0 or w.lower() not in ('and', 'of', 'the', 'at', 'on') else w.lower()
                     for i, w in enumerate(n.title().split()))
    return re.sub(r'\bMc([a-z])', lambda m: 'Mc' + m.group(1).upper(), n)


def dedupe_parks(feats):
    """One feature per distinct park, largest polygon wins, every folded-in source name kept in `aka`.
    A county park and its best-overlapping city polygon are the same park only when either name's first
    word appears in the other (MCKOY PARK ~ Henry Bacon McKoy Park, ELLA MAE LOGAN PARK ~ Logan Park);
    otherwise they are neighbours (GREENVILLE ZOO inside Cleveland Park) and both stay."""
    first = lambda n: n.split()[0].upper()
    adopted, out = set(), []
    for f in feats:
        p = f['properties']
        raw, city = p['name'], p.pop('city_name', None)
        p['name'], p['aka'] = park_name(raw), []
        if city and (first(raw) in city.upper() or first(city) in raw.upper()):
            adopted.add(park_name(city))
            if first(raw) in city.upper():  # the city spelling is the nicer one
                p['name'], p['aka'] = park_name(city), [park_name(raw)]
            else:
                p['aka'] = [park_name(city)]
        out.append(f)
    out = [f for f in out if f['properties']['source'] != 'city.Parks' or f['properties']['name'] not in adopted]
    best = {}
    for f in sorted(out, key=lambda f: -f['properties']['area_ha']):
        p = f['properties']
        if p['name'] in best:  # same name, smaller piece: remember it, keep the largest polygon
            best[p['name']]['properties']['aka'] += p['aka']
        else:
            best[p['name']] = f
    for f in best.values():
        f['properties']['aka'] = sorted(set(f['properties']['aka']) - {f['properties']['name']})
    return list(best.values())


def export(name, conn):
    spec = LAYERS[name]
    feats = spec() if callable(spec) else []
    for sql in ([] if callable(spec) else spec):
        for row in conn.execute(sa.text(sql)).mappings():
            if not row['gj']:
                continue
            geom = json.loads(row['gj'])
            if not geom.get('coordinates') and not geom.get('geometries'):
                continue  # empty after clipping
            props = {k: clean(v) for k, v in row.items() if k not in ('gj', 'g')}
            feats.append({'type': 'Feature', 'geometry': geom, 'properties': props})
    if name == 'parks':
        feats = dedupe_parks(feats)
    if name == 'neighborhoods':
        for f in feats:
            f['properties']['name'] = park_name(f['properties']['name'])
    path = OUT / f'{name}.geojson'
    path.write_text(json.dumps({'type': 'FeatureCollection', 'features': feats}, separators=(',', ':')))
    xs, ys = [], []
    for f in feats:
        g = f['geometry']
        for gg in g.get('geometries', [g]):
            for p in walk(gg['coordinates']):
                xs.append(p[0]); ys.append(p[1])
    bbox = [round(min(xs), 5), round(min(ys), 5), round(max(xs), 5), round(max(ys), 5)] if xs else None
    print(f'{name:16s} rows={len(feats):7d} bytes={path.stat().st_size:10d} bbox={bbox}', flush=True)


if __name__ == '__main__':
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("data/geo/*.geojson")  # b36: real data build only with --write (docs/TESTING.md)
    OUT.mkdir(parents=True, exist_ok=True)
    conn = ro()
    for name in sys.argv[1:] or LAYERS:
        export(name, conn)
