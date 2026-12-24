#!/bin/bash
# OpenStreetMap extract -> the layers build_tiles.py draws, in Web Mercator. Needs GDAL with its OSM driver.
#   tool/tiles/prepare.sh georgia-latest.osm.pbf work_dir
set -e
here=$(cd "$(dirname "$0")" && pwd); pbf=$(realpath "$1"); out=$2; mkdir -p "$out"
export OSM_CONFIG_FILE=$here/osmconf.ini OSM_MAX_TMPFILE_SIZE=2000
# A fresh file each time: emptying an old one takes GDAL longer than writing it.
take() { rm -f "$out/$1.gpkg"; ogr2ogr -f GPKG -t_srs EPSG:3857 -nln "$1" "$out/$1.gpkg" "$pbf" "$2" -where "$3" -nlt "$4" -skipfailures; }
take points points "place IS NOT NULL OR natural = 'peak'" POINT &
take lines lines "highway IS NOT NULL OR waterway IS NOT NULL OR railway IS NOT NULL OR natural = 'coastline' OR aeroway IS NOT NULL" LINESTRING &
take land multipolygons "building IS NULL AND (natural IS NOT NULL OR landuse IS NOT NULL OR leisure IS NOT NULL OR waterway IS NOT NULL OR aeroway IS NOT NULL)" MULTIPOLYGON &
take buildings multipolygons "building IS NOT NULL" MULTIPOLYGON &
take country multipolygons "boundary = 'administrative' AND admin_level = '2' AND name = 'საქართველო'" MULTIPOLYGON &
wait
