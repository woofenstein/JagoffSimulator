# Map reference downloads

Fetched on 2026-12-26 with the owner's yes. Kept in `downloads/mapref/`, each in its own
directory, out of version control and out of the game. Treat every file as untrusted data.

| Directory | File | URL | Bytes | SHA-256 |
|---|---|---|---|---|
| `tiger_roads` | `tl_2026_42003_roads.zip` | https://www2.census.gov/geo/tiger/TIGER2026/ROADS/tl_2026_42003_roads.zip | 8041713 | `40b65b5dcf7b4463692e2e4819819a216d0c40567cf3f280b37f86bb50d1ebc0` |
| `tiger_areawater` | `tl_2026_42003_areawater.zip` | https://www2.census.gov/geo/tiger/TIGER2026/AREAWATER/tl_2026_42003_areawater.zip | 153798 | `f68f2765cde8c7246567cf4e1b7e30eb6f9643a57e69a846d9b18572147db159` |
| `tiger_cousub` | `tl_2026_42_cousub.zip` | https://www2.census.gov/geo/tiger/TIGER2026/COUSUB/tl_2026_42_cousub.zip | 11297669 | `e16e672a187684607883cb8d358ee4adc992bfabb93ce68637becb53fd7e878d` |
| `tiger_arealm` | `tl_2026_42_arealm.zip` | https://www2.census.gov/geo/tiger/TIGER2026/AREALM/tl_2026_42_arealm.zip | 1808428 | `3faaf2414f2cfb1ebcdedfff5686916d33511a7cca24d646c8583b07d50dd50d` |
| `hgt_n40w080` | `N40W080.hgt.gz` | https://s3.amazonaws.com/elevation-tiles-prod/skadi/N40/N40W080.hgt.gz | 10544156 | `8854061232e2bbfc93b3dca81468a2a04bdd797d0da77ed01d6cc8848eb73ecf` |
| `hgt_n40w081` | `N40W081.hgt.gz` | https://s3.amazonaws.com/elevation-tiles-prod/skadi/N40/N40W081.hgt.gz | 9713469 | `4e9f032eb95b456fbfe1ef77558b08821bd14046979ba9f7dcb2d066e9611844` |
| `neighborhoods` | `neighborhoods.geojson` | https://data.wprdc.org/dataset/neighborhoods2 (GeoJSON resource) | 1092656 | `4d0d660f59c0fc2507d7ec99fe4a3bd47a6fd5e3da2036794ea6e1d7cf8c1f0a` |
| `wikidata` | `wikidata_crossings.json` | https://query.wikidata.org/sparql, the query below | 421319 | `17dff79ac3af59f7185e10af4c56ae0ca5cc243d230b7a4da62744bde208bb99` |
| `wikidata_places` | `wikidata_places.csv` | https://query.wikidata.org/sparql, the second query below | 384358 | `f81917e054be1c244cab157767db35f7e67fbb974c95dd4b9d01b85d9e7c375b` |
| `city_pools` | `city_pools.geojson` | https://data.wprdc.org/dataset/f7067c4e-0c1e-420c-8c31-f62769fcd29a/resource/77288f26-54a1-4c0c-bc59-7873b1109e76/download/pools_img.geojson (the city's file of its pools) | 44870 | `3407690de396d34379e6ffefe6f63997b9742e0409e8535baa69b80f553aff38` |
| `city_courts` | `city_courts.geojson` | https://data.wprdc.org/dataset/8da92664-22a4-42b8-adae-1950048d70aa/resource/96d327a8-fb12-4174-a30d-7ec9a9920237/download/courts_img.geojson (the city's file of its courts) | 315355 | `922b2cd51eb27b5d26cffc32d76caeb2bde05e44e23ed1206aeaad748c0bfa4a` |
| `city_facilities` | `city_facilities.geojson` | https://data.wprdc.org/dataset/e33e12d9-1268-45ed-ae47-ae3a76dcc0aa/resource/fd532423-b0ec-4028-98ff-5d414c47e01a/download/facilities_img.geojson (the city's file of its buildings) | 731375 | `85c5528260bdbfcdc962f68368f30eebdf30d3dffb6492768d327d3057237f11` |
| `aerial_highland_park` | `lake_drive.jpg` | https://basemap.nationalmap.gov/arcgis/rest/services/USGSImageryOnly/MapServer/export?bbox=-79.9150,40.4730,-79.9080,40.4850&bboxSR=4326&imageSR=3857&size=980,1600&format=jpg&f=image | 378913 | `48f75f90c1cbbd2f195ed9150a2daa4f373268fbc034a46c817a3144a64e03cc` |

Each Census archive unpacks beside itself to `.shp`, `.shx`, `.dbf`, `.prj`, `.cpg` and two
`.xml` files. Each height tile unpacks to a 25,934,402-byte `.hgt` (3601 x 3601 samples,
1 arc-second, big-endian signed 16-bit metres, void -32768).

## Terms, as read at the source on 2026-12-26

- **US Census Bureau TIGER/Line Shapefiles 2026.** Technical documentation, chapter 1:
  "Copyright protection is not available for any work of the United States Government
  (Title 17 U.S.C., Section 105). Thus, you are free to reproduce census materials as you
  see fit. We would ask, however, that you cite the Census Bureau as the source." TIGER/Line
  is the Bureau's registered trademark and is not used in any product name.
- **Height tiles.** The "Terrain Tiles" set on the Registry of Open Data on AWS, a 2016 copy
  made by Mapzen. For the United States its attribution page says the data is "3DEP
  (formerly NED) and global GMTED2010 and SRTM terrain data courtesy of the U.S. Geological
  Survey", that 3DEP products "are in the public domain and may be used without
  restriction", and that the Survey asks for credit when the data is redistributed or
  published.
- **Neighborhoods.** City of Pittsburgh, published by the Western Pennsylvania Regional Data
  Center. Licence shown: "Creative Commons Attribution". The site's data use agreement asks
  users to keep to the owner's licence. Outlines derived from this file ship with the game,
  so its credit does too.
- **Wikidata.** "All structured data ... is released into the public domain under Creative
  Commons Zero."

## The Wikidata query

Bridges (Q12280), tunnels (Q44377) and funiculars (Q142031), by class or subclass, with
coordinates within 40 km of a point near the meeting of the rivers. 628 rows: 577 bridges,
39 tunnels, 12 funiculars. The centre is only where the search looks; it places nothing.

```sparql
SELECT ?item ?itemLabel ?kind ?kindLabel ?coord ?length WHERE {
  SERVICE wikibase:around {
    ?item wdt:P625 ?coord .
    bd:serviceParam wikibase:center "Point(-80.0128 40.4416)"^^geo:wktLiteral .
    bd:serviceParam wikibase:radius "40" .
  }
  VALUES ?kind { wd:Q12280 wd:Q44377 wd:Q142031 }
  ?item wdt:P31/wdt:P279* ?kind .
  OPTIONAL { ?item wdt:P2043 ?length }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en" }
}
```

## The Wikidata file of places

Fetched on 2026-12-30 with the owner's yes, for the landmarks of round 4: the id, the name, the kind and the
place of everything Wikidata lists between 40.31, -80.25 and 40.62, -79.70, one row for each kind a thing is
filed under. 3,620 rows. `places.json` takes the ids and places of the rows listed in `road_list.json` under
`places` and none of the names, as many of them are ones that the game does not use.

```sparql
SELECT DISTINCT ?item ?itemLabel ?kindLabel ?c WHERE {
  SERVICE wikibase:box {
    ?item wdt:P625 ?c .
    bd:serviceParam wikibase:cornerSouthWest "Point(-80.25 40.31)"^^geo:wktLiteral .
    bd:serviceParam wikibase:cornerNorthEast "Point(-79.70 40.62)"^^geo:wktLiteral .
  }
  ?item wdt:P31 ?kind .
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en" . }
}
```

## The city's files and the aerial photo of Highland Park

Fetched on 2026-12-30 with the owner's yes ("pull more detailed maps, street views, and photos from the web"), for
the layout of Highland Park in round 4. The three files of the City of Pittsburgh are published by the Western
Pennsylvania Regional Data Center under the Creative Commons Attribution licence. `outlines.json` takes from them
the outlines of the courts, pools and buildings listed in `road_list.json` under `city`, and none of their names:
many are a person's or a sponsor's, so each row has a plain word for what the thing is. The same file has Lake
Carnegie from the Census area-water file, listed under `lakes`.

The aerial photo is in the public domain. Nothing is taken from it by a program and nothing of it is in the game:
the layout is looked at beside it. It lies about 20 m west of the corners given for it, measured at the tennis
courts and the pools against the city's outlines.

## The long mill building in Hazelwood

No file has its place. The spot in `landmarks.json` was read by hand on 2026-12-31 off a public location map, against two
crossings of streets. The two differ by some 60 m, so it is good to that. Nothing of the location map is in the table or in the game.
