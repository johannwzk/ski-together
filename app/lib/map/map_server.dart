/// Where the background map comes from. What is kept for offline use has to be
/// asked for with exactly the addresses and fonts the map style uses.
library;

const mapTilesInfo = 'https://tiles.openfreemap.org/planet';
const mapGlyphs = 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf';
const mapFontBold = ['Noto Sans Bold'];
const mapFontRegular = ['Noto Sans Regular'];

/// The tiles end here; the map draws them larger when zoomed in further.
const mapTilesMaxZoom = 14;
