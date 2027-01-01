# Licence of the data in this folder

These files are **not** covered by the project's MIT licence.

Roads, woods, house outlines and everything cut or painted into the ground from them are derived from
OpenStreetMap: **© OpenStreetMap contributors**, available under the Open Database License (ODbL) 1.0,
https://opendatacommons.org/licenses/odbl/1-0/ and https://www.openstreetmap.org/copyright.
This folder is a derivative database and is offered under the same licence.

Heights come from the Shuttle Radar Topography Mission (SRTM) 1 arc-second data, courtesy of the
**U.S. Geological Survey** (public domain).

Names and all tags other than the kind of road have been removed. The streams are drawn from the heights by
our own script. The files are rebuilt by `node world/region/source/own_track.js kakamega_forest <folder with the source data>` and then
`node world/region/source/bake.js kakamega_forest <folder with the source data>`; the source data is not part of this repository.
