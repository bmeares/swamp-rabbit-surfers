"""Offline map suggestions from checked-in names and genuine OSM address tags."""
import json
import os
import re

from shapely.geometry import LineString, Point, shape
from shapely import make_valid
from shapely.ops import unary_union
from pyproj import Transformer

from focus import GEO, GAME, LAT0, LON0, features, project_geom


def normalize(name):
    return " ".join(re.findall(r"[a-z0-9]+", name.lower()))


def build(world, focus, landmarks):
    tm = Transformer.from_crs("EPSG:4326", f"+proj=tmerc +lat_0={LAT0} +lon_0={LON0} +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs", always_xy=True)

    def xz(lon, lat):
        x, north = tm.transform(lon, lat)
        return [round(x, 1), round(-north, 1)]

    entries, seen = [], set()

    def add(name, kind, point, source, key=None):
        if not name or not point or not focus.covers(Point(point)):
            return
        n = normalize(name)
        if not n:
            return
        ident = (kind, n) if key is None else (kind, key)
        if ident in seen:
            return
        rounded = [round(point[0], 1), round(point[1], 1)]
        if not focus.covers(Point(rounded)):
            local = Point(point).buffer(2).intersection(focus)
            if local.is_empty:
                return
            inside = local.representative_point()
            rounded = [round(inside.x, 1), round(inside.y, 1)]
            if not focus.covers(Point(rounded)):
                return
        seen.add(ident)
        entries.append({"name": name, "key": n, "kind": kind, "xz": rounded, "source": source})

    # Use the clipped road geometry for a point that is actually in the focus.
    for road in world["roads"]:
        if road.get("name") and len(road["pts"]) > 1:
            add(road["name"], "street", LineString(road["pts"]).interpolate(0.5, normalized=True).coords[0], "OSM highway")
    for f in features("streets"):
        name = f.get("properties", {}).get("name")
        if name:
            g = project_geom(shape(f["geometry"]))
            # GIS streets add names absent in the OSM road extract.
            middle = g.intersection(focus)
            if not middle.is_empty and middle.geom_type in ("LineString", "MultiLineString"):
                line = middle if middle.geom_type == "LineString" else max(middle.geoms, key=lambda q: q.length)
                if line.length:
                    add(name.title(), "street", line.interpolate(0.5, normalized=True).coords[0], "county streets")
    places = json.load(open(os.path.join(GAME, "places.json"))) if os.path.exists(os.path.join(GAME, "places.json")) else {}
    authored_food = json.load(open(os.path.join(GAME, "content/restaurants.json")))
    for restaurant in authored_food.get("restaurants", []):
        point = places.get("restaurants", {}).get(restaurant["id"])
        if point:
            add(restaurant["name"], "business", point, "authored restaurants.json")
    for lm in landmarks:
        add(lm.get("name"), "landmark", [lm["x"], lm["z"]], "landmarks.json")
    for layer, kind in (("businesses", "business"), ("landmarks", "landmark"), ("parks", "park"), ("neighborhoods", "neighborhood"), ("neighborhoods_manual", "neighborhood")):
        for f in features(layer):
            p = f.get("properties", {})
            name = p.get("name")
            if not name or not f.get("geometry"):
                continue
            g = project_geom(shape(f["geometry"]))
            if not g.is_valid:
                g = make_valid(g)
            inside = g.intersection(focus)
            if inside.is_empty:
                continue
            point = inside if inside.geom_type == "Point" else inside.representative_point()
            add(name, kind, [point.x, point.y], "data/geo/" + layer + ".geojson")
            if kind == "business" and p.get("address"):
                add(p["address"], "address", [point.x, point.y], "businesses.geojson explicit address")
    for item in places.get("ambient_food", []):
        add(item["name"], "business", item["xz"], "places.json ambient_food")
    # The cached Overpass extract has real addr:housenumber + addr:street tags.
    # No GIS parcel-number inference or street-range interpolation is used.
    osm = json.load(open(os.path.join(os.path.dirname(__file__), "cache/overpass_v2.json")))
    for el in osm["elements"]:
        tags = el.get("tags", {})
        if el.get("geometry"):
            pts = el["geometry"]
            lon = sum(p["lon"] for p in pts) / len(pts)
            lat = sum(p["lat"] for p in pts) / len(pts)
        elif "lon" in el and "lat" in el:
            lon, lat = el["lon"], el["lat"]
        else:
            continue
        point = xz(lon, lat)
        if tags.get("addr:housenumber") and tags.get("addr:street"):
            name = tags["addr:housenumber"] + " " + tags["addr:street"]
            add(name, "address", point, "OSM " + el["type"] + "/" + str(el["id"]) + " explicit addr tags", key=normalize(name))
        if tags.get("name") and any(k in tags for k in ("shop", "amenity", "tourism", "office")):
            add(tags["name"], "business", point, "OSM " + el["type"] + "/" + str(el["id"]))
    entries.sort(key=lambda e: (e["key"], e["kind"], e["xz"]))
    result = {"version": 1, "coordinate_system": "world_xz_m", "entries": entries}
    with open(os.path.join(GAME, "search_index.json"), "w") as f:
        json.dump(result, f, separators=(",", ":"))
    return {kind: sum(e["kind"] == kind for e in entries) for kind in sorted({e["kind"] for e in entries})}
