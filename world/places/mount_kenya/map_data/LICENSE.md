# Licence of the data in this folder

Heights come from the Shuttle Radar Topography Mission (SRTM) 1 arc-second data, courtesy of the
**U.S. Geological Survey** (public domain).

The tracks and the tarns are drawn from the same heights by our own script; no map data is used here. The two summits, which the survey cuts short, have their true heights back.
The files are rebuilt by `node world/region/source/own_track.js mount_kenya <folder with the source data>` and then
`node world/region/source/bake.js mount_kenya <folder with the source data>`; the source data is not part of this repository.
