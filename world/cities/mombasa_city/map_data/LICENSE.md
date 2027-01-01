# Licence of the data in this folder

These files are **not** covered by the project's MIT licence.

Streets, footpaths, railway, building outlines, water and green areas are derived from
OpenStreetMap: **© OpenStreetMap contributors**, available under the Open Database License (ODbL) 1.0,
https://opendatacommons.org/licenses/odbl/1-0/ and https://www.openstreetmap.org/copyright.
This folder is a derivative database and is offered under the same licence.

Heights come from the Shuttle Radar Topography Mission (SRTM) 1 arc-second data, courtesy of the
**U.S. Geological Survey** (public domain).

Names and all tags have been removed; kinds, widths and most numbers of floors are our own estimates. The files are rebuilt by
`node world/city/source/bake_city.js mombasa_city <folder with the source data>`; the source data is not part of this repository.

What lies round the city (around.json) is rebuilt by `node world/city/source/surroundings.js <folder with the source data> mombasa_city`.
