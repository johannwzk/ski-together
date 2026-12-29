#!/bin/sh
# Writes huts, restaurants, cafés, bars and toilets of the Alps and Andorra to
# <folder>/places.geojsonseq. Needs curl and osmium-tool.
set -eu
cd "$1"
for region in alps/alps andorra; do
  file=$(basename "$region")
  curl -fsSL --retry 3 -A "ski-together-map-data" -o "$file.osm.pbf" \
    "https://download.geofabrik.de/europe/$region-latest.osm.pbf"
  osmium tags-filter "$file.osm.pbf" --overwrite -o "$file-places.osm.pbf" \
    nwr/amenity=restaurant,cafe,bar,pub,biergarten,fast_food,toilets nwr/tourism=alpine_hut
  rm "$file.osm.pbf"
done
cat > export.json <<'JSON'
{ "linear_tags": false, "area_tags": true,
  "include_tags": ["name", "amenity", "tourism", "access"] }
JSON
osmium merge alps-places.osm.pbf andorra-places.osm.pbf --overwrite -o places.osm.pbf
osmium export places.osm.pbf -c export.json --add-unique-id=type_id \
  --geometry-types=point,polygon -f geojsonseq -x print_record_separator=false \
  --overwrite -o places.tmp
mv places.tmp places.geojsonseq
