"""Build and apply the v3 detailed-world boundary in the game's metre frame."""
import json
import os

from shapely.geometry import LineString, Point, shape, mapping
from shapely.ops import transform, unary_union
from pyproj import Transformer
from pyproj.enums import TransformDirection

GEO = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../data/geo"))
GAME = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../game/data"))
LAT0, LON0 = 34.84545, -82.40113
TM = Transformer.from_crs("EPSG:4326", f"+proj=tmerc +lat_0={LAT0} +lon_0={LON0} +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs", always_xy=True)


def features(name):
    with open(os.path.join(GEO, name + ".geojson")) as f:
        return json.load(f)["features"]


def project_geom(geometry):
    return transform(lambda x, y, z=None: (TM.transform(x, y)[0], -TM.transform(x, y)[1]), geometry)


def _point(lon, lat):
    x, north = TM.transform(lon, lat)
    return Point(x, -north)


def build(write=False):  # b36: read-only by default (check_focus.py overwrote the shipped focus.json); osm_to_world.py --write passes True
    bounds = features("boundaries")
    city = next(f for f in bounds if f["properties"].get("kind") == "city_limits" and f["properties"].get("name") == "City of Greenville")
    tr = next(f for f in bounds if f["properties"].get("name") == "Travelers Rest" and f["properties"].get("kind") == "municipality")
    paris = next(f for f in features("parks") if f["properties"].get("name") == "Paris Mountain State Park")
    parts = [project_geom(shape(f["geometry"])) for f in (city, tr, paris)]
    # The BWG SRT segment layer is the local official owner/line export. Keep the
    # Green main line through TR and its in-town Gold spur; exclude unrelated Blue
    # and Orange branches from this northbound corridor.
    srt = []
    for f in features("srt_segments"):
        p = f["properties"]
        if p.get("line") == "Green" or (p.get("line") == "Gold" and "Travelers Rest" in p.get("owner", "")):
            srt.append(project_geom(shape(f["geometry"])))
    parts.append(unary_union(srt).buffer(500, resolution=8))
    # There is no published campus parcel in the checked-in layers. Construct
    # an envelope around the campus's named lake, bell tower, chapel, library,
    # athletics and campus roads from the checked-in OSM extract.
    osm = json.load(open(os.path.join(os.path.dirname(__file__), "cache/overpass_v2.json")))
    campus = []
    for el in osm["elements"]:
        tags = el.get("tags", {})
        name = tags.get("name", "")
        operator = tags.get("operator", "")
        if ("Furman" in name or "Furman University" in operator or name in ("James Buchanan Duke Library", "Charles E Daniel Chapel", "North Lake")) and el.get("geometry"):
            # Exclude similarly named off-campus streets and facilities.
            coords = el["geometry"]
            if all(34.913 <= q["lat"] <= 34.939 and -82.455 <= q["lon"] <= -82.421 for q in coords):
                campus.extend(_point(q["lon"], q["lat"]) for q in coords)
    if not campus:
        raise ValueError("Furman campus source features absent")
    parts.append(unary_union(campus).convex_hull.buffer(160, resolution=8))
    # Paris Mountain must be continuously reachable on foot: join the park polygon to the city/TR polygon with a
    # 300 m-radius corridor across the gap (Bennett 2026-09-28: no isolated Paris Mountain).
    from shapely.ops import nearest_points
    base = unary_union(parts).buffer(0)
    if base.geom_type == "MultiPolygon":
        big = max(base.geoms, key=lambda g: g.area)
        park = project_geom(shape(paris["geometry"]))
        for g in base.geoms:
            if g is not big and g.intersects(park) and g.area > 1e6:
                a, b = nearest_points(big, g)
                parts.append(LineString([a, b]).buffer(300, resolution=8))
    union = unary_union(parts).buffer(0)
    polygons = list(union.geoms) if union.geom_type == "MultiPolygon" else [union]
    polygons.sort(key=lambda g: (-g.area, g.bounds))
    geographic = transform(lambda x, z: TM.transform(x, -z, direction=TransformDirection.INVERSE), union)
    geo = {"type": "FeatureCollection", "features": [{"type": "Feature", "properties": {
        "name": "Greenville detailed world", "source": "City of Greenville city_limits; Travelers Rest municipality; BWG SRT owner segments; county POI_PARK Paris Mountain; campus OSM feature envelope",
        "coordinate_system": "EPSG:4326", "srt_buffer_m": 500, "campus_envelope_m": 160, "campus_boundary_approx": True}, "geometry": mapping(geographic)}]}
    if write:
        with open(os.path.join(GEO, "focus.geojson"), "w") as f:
            json.dump(geo, f, separators=(",", ":"))
    payload = {"version": 1, "coordinate_system": "world_xz_m", "source": geo["features"][0]["properties"]["source"],
               "polygons": [{"outer": [[round(x, 1), round(z, 1)] for x, z in p.exterior.coords],
                             "holes": [[[round(x, 1), round(z, 1)] for x, z in r.coords] for r in p.interiors]} for p in polygons]}
    if write:
        with open(os.path.join(GAME, "focus.json"), "w") as f:
            json.dump(payload, f, separators=(",", ":"))
    return union, payload


def clip_lines(lines, geom, dict_pts=False):
    """Keep each contiguous inside run, including exact boundary crossing points."""
    result = []
    for item in lines:
        pts = item["pts"] if dict_pts else item
        if len(pts) < 2:
            continue
        clipped = LineString(pts).intersection(geom)
        segments = [clipped] if clipped.geom_type == "LineString" else list(getattr(clipped, "geoms", []))
        for segment in segments:
            if segment.geom_type != "LineString" or segment.length < 0.1:
                continue
            coords = [[round(x, 1), round(z, 1)] for x, z in segment.coords]
            result.append({**item, "pts": coords} if dict_pts else coords)
    return result


def apply(world, geom, payload):
    from shapely.prepared import prep
    ready = prep(geom)
    world["focus"] = payload
    for key in ("roads", "runways", "taxiways"):
        if key in world:
            world[key] = clip_lines(world[key], geom, key in ("roads", "runways"))
    old_trail = world.get("trail", [])
    trail, srt = [], []
    old_srt = set(world.get("srt", []))
    old_connectors = set(world.get("connectors", []))
    connectors = []
    for i, line in enumerate(old_trail):
        for segment in clip_lines([line], geom):
            if i in old_srt:
                srt.append(len(trail))
            if i in old_connectors:
                connectors.append(len(trail))
            trail.append(segment)
    world["trail"], world["srt"] = trail, srt
    world["connectors"] = connectors
    for key in ("sidewalks",):
        if key in world:
            world[key] = clip_lines(world[key], geom)
    for key in ("lamps", "signals"):
        if key in world:
            world[key] = [p for p in world[key] if ready.covers(Point(p))]
    for key in ("buildings", "aeroway_buildings"):
        if key in world:
            from shapely import make_valid
            kept = []
            for b in world[key]:
                if len(b["pts"]) < 3:
                    continue
                footprint = shape({"type": "Polygon", "coordinates": [b["pts"] + [b["pts"][0]]]})
                if not footprint.is_valid:
                    footprint = make_valid(footprint)
                if not ready.intersects(footprint):
                    continue
                clipped = footprint if ready.covers(footprint) else footprint.intersection(geom)
                polys = [clipped] if clipped.geom_type == "Polygon" else list(getattr(clipped, "geoms", []))
                for poly in polys:
                    if poly.geom_type == "Polygon" and poly.area > 1:
                        kept.append({**b, "pts": [[round(x, 1), round(z, 1)] for x, z in list(poly.exterior.coords)[:-1]]})
            world[key] = kept
    if "parks" in world:
        from shapely import make_valid
        parks = []
        for pts in world["parks"]:
            if len(pts) < 3:
                continue
            park = shape({"type": "Polygon", "coordinates": [pts + [pts[0]]]})
            if not park.is_valid:
                park = make_valid(park)
            part = park.intersection(geom)
            polys = [part] if part.geom_type == "Polygon" else list(getattr(part, "geoms", []))
            parks.extend([[[round(x, 1), round(z, 1)] for x, z in list(poly.exterior.coords)[:-1]]
                          for poly in polys if poly.geom_type == "Polygon" and poly.area > 1])
        world["parks"] = parks
    # Natural water and distant canopy stay broad as part of the vista.
    return world
