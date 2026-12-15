"""Builds assets/ge_border.json: Georgia's land border, from EuroRegionalMap (ERM) by EuroGeographics.

    python3 tool/border/build_border.py path/to/FullEurope.gpkg

The GeoPackage is the open download from https://www.mapsforeurope.org/datasets/euro-regional-map. It is several
gigabytes: keep it outside the project, and never commit it or a personal download link.

Takes the four land lines of the layer PolbndL (with Russia, Azerbaijan, Armenia and Turkey); the sea side is left
out, because the base map draws the coast already. Each line is simplified once, with both ends kept, so the lines
still meet. The ends and every place in INSIDE are checked before anything is written.

ERM is in ETRS89 and the app in WGS84: under a metre or so apart, far below the simplification. Needs GDAL's Python
bindings (python3-gdal).
"""
import json
import sys
from pathlib import Path

from osgeo import ogr, osr

ogr.UseExceptions()
osr.UseExceptions()

TOLERANCE = 100  # metres: about a pixel at zoom 10, the closest the line is drawn
OUT = Path(__file__).resolve().parents[2] / "assets" / "ge_border.json"
NEIGHBOURS = ["GE#RU", "AZ#GE", "AM#GE", "GE#TR"]  # from the Black Sea round to the Black Sea
INSIDE = {"Sukhumi": (41.0015, 43.0015), "Gali": (41.735, 42.626), "Tskhinvali": (43.966, 42.228),
          "Akhalgori": (44.483, 42.127), "Java": (43.92, 42.39), "Tbilisi": (44.80, 41.70)}


def reference(definition):
    ref = osr.SpatialReference()
    ref.SetFromUserInput(definition)
    ref.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
    return ref


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    source = ogr.Open(sys.argv[1], 0)
    degrees = reference("EPSG:4326")
    metres = reference("+proj=laea +lat_0=42.2 +lon_0=43.4 +datum=WGS84 +units=m")
    to_metres = osr.CoordinateTransformation(degrees, metres)
    to_degrees = osr.CoordinateTransformation(metres, degrees)

    country = source.GetLayerByName("PolbndA")
    country.SetAttributeFilter("ICC = 'GE'")
    feature = country.GetNextFeature()
    polygon = feature.GetGeometryRef()
    for name, (lon, lat) in INSIDE.items():
        point = ogr.Geometry(ogr.wkbPoint)
        point.AddPoint_2D(lon, lat)
        if not polygon.Contains(point):
            sys.exit(f"{name} is outside Georgia in this file: nothing written")

    layer = source.GetLayerByName("PolbndL")
    lines = []
    for code in NEIGHBOURS:
        layer.SetAttributeFilter(f"ICC = '{code}' AND USE = 1")
        found = [f.GetGeometryRef().Clone() for f in layer]
        if len(found) != 1 or found[0].GetGeometryCount() > 1:
            sys.exit(f"{code}: expected one line")
        line = found[0]
        line.AssignSpatialReference(None)
        line.Transform(to_metres)
        line = line.Simplify(TOLERANCE)
        line.Transform(to_degrees)
        points = [[round(line.GetX(i), 4), round(line.GetY(i), 4)] for i in range(line.GetPointCount())]
        # Head to tail, so the next line starts where this one stops.
        if lines and points[0] != lines[-1][-1]:
            points.reverse()
        if lines and points[0] != lines[-1][-1]:
            if len(lines) == 1:
                lines[0].reverse()
            if points[0] != lines[-1][-1]:
                points.reverse()
            if points[0] != lines[-1][-1]:
                sys.exit(f"{code} doesn't meet the line before it")
        lines.append(points)

    data = {"source": "EuroRegionalMap 2026, © EuroGeographics; Georgia: National Agency of Public Registry. "
                      "https://www.mapsforeurope.org/licence. Simplified to 100 m for GeoClass.",
            "lines": lines}
    OUT.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{OUT.name}: {sum(map(len, lines))} points, {OUT.stat().st_size / 1024:.0f} KB")
    del feature


if __name__ == "__main__":
    main()
