# Licence of the data in this folder

Heights come from the Shuttle Radar Topography Mission (SRTM) 1 arc-second data, courtesy of the
**U.S. Geological Survey** (public domain).

The shore of the lake and the track beside it are drawn from the same heights by our own script; no map data is used here.
The files are rebuilt by `node world/region/source/soda_lake.js <folder with the source data>` and then
`node world/region/source/bake.js bogoria <folder with the source data>`; the source data is not part of this repository.
