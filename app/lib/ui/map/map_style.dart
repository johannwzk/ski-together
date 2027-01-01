import 'dart:convert';

import '../../map/map_server.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'place_sign.dart';

/// Names of images the map view draws and adds once the style is loaded.
const arrowImage = 'arrow';
const meetImage = 'meet';

/// Colours of the landscape. Everything stays pale (or dark) and nearly grey so
/// that only pistes, lifts and people carry colour.
class _Land {
  const _Land({
    required this.snow,
    required this.wood,
    required this.water,
    required this.building,
    required this.road,
    required this.roadRim,
    required this.shadow,
    required this.highlight,
    required this.text,
    required this.halo,
    required this.lift,
    required this.liftText,
  });

  static const light = _Land(
    snow: '#f6f9fb',
    wood: '#dfe8e3',
    water: '#b9d3e4',
    building: '#d0d7dd',
    road: '#ffffff',
    roadRim: '#c5ced6',
    shadow: '#5d7b96',
    highlight: '#ffffff',
    text: '#3f4d58',
    halo: '#ffffff',
    lift: '#0e1a24',
    liftText: '#0e1a24',
  );

  static const dark = _Land(
    snow: '#18232b',
    wood: '#14211f',
    water: '#0c2a3d',
    building: '#2a3842',
    road: '#33424d',
    roadRim: '#111a20',
    shadow: '#03070a',
    highlight: '#5d7486',
    text: '#a9b8c3',
    halo: '#0b1217',
    lift: '#e8eff3',
    liftText: '#f2f6f8',
  );

  final String snow;
  final String wood;
  final String water;
  final String building;
  final String road;
  final String roadRim;
  final String shadow;
  final String highlight;
  final String text;
  final String halo;
  final String lift;
  final String liftText;
}

/// The whole MapLibre style. The app's own data sits in GeoJSON sources that
/// start empty and are filled by the map view. [tiles] is the address of tiles
/// kept on the phone; without it the server says which ones are the newest.
/// [faded] sets pistes and lifts back, for a map that is about a recorded track.
String buildMapStyle({required bool dark, String? tiles, bool faded = false}) => jsonEncode({
  'version': 8,
  'name': dark ? 'Ski Together night' : 'Ski Together day',
  'glyphs': mapGlyphs,
  // Fading signs in would draw the map on and on while people move, and let them flicker.
  'transition': {'duration': 0, 'delay': 0},
  'sources': {
    'land': tiles == null
        ? {'type': 'vector', 'url': mapTilesInfo}
        : {
            'type': 'vector',
            'tiles': [tiles],
            'maxzoom': mapTilesMaxZoom,
          },
    'terrain': {
      'type': 'raster-dem',
      'tiles': ['https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png'],
      'encoding': 'terrarium',
      'tileSize': 256,
      'maxzoom': 13,
    },
    for (final id in [
      'pistes',
      'steepness',
      'piste-names',
      'lifts',
      'stations',
      'junctions',
      'huts',
      'own-places',
      'track',
      'people',
      'me',
      'meet',
      'highlight',
      'spot',
    ])
      id: {
        'type': 'geojson',
        // The usual tolerance would make corners of the round bends again.
        'tolerance': 0.1,
        'data': {'type': 'FeatureCollection', 'features': <Object>[]},
      },
  },
  'layers': [
    ..._landscape(dark ? _Land.dark : _Land.light, dark),
    for (final layer in [
      ..._skiArea(dark ? _Land.dark : _Land.light, dark),
      ..._labels(dark ? _Land.dark : _Land.light, dark),
    ])
      faded ? _faded(_palePistes(layer)) : _palePistes(layer),
    ..._people(dark ? _Land.dark : _Land.light, dark),
  ],
});

/// [layer] with pistes pale that are harder than one likes: still there, for the
/// way they lead, but nothing to look at.
Map<String, Object?> _palePistes(Map<String, Object?> layer) {
  if (!const {'pistes', 'steepness', 'piste-names'}.contains(layer['source'])) return layer;
  final paint = (layer['paint'] as Map?)?.cast<String, Object?>() ?? const {};
  Map<String, Object> opacity(String property, num pale) => {
    property: [
      'case',
      [
        '==',
        ['get', 'pale'],
        true,
      ],
      pale,
      paint[property] ?? 1,
    ],
  };
  return {
    ...layer,
    'paint': {
      ...paint,
      ...switch (layer['type']) {
        'line' => opacity('line-opacity', 0.25),
        'fill' => opacity('fill-opacity', 0.05),
        'symbol' when layer['id'] == 'piste-numbers' => {
          ...opacity('icon-opacity', 0.35),
          ...opacity('text-opacity', 0.6),
        },
        'symbol' when layer['id'] == 'piste-names' => opacity('text-opacity', 0.45),
        // An arrow would call for skiing it.
        'symbol' => opacity('icon-opacity', 0),
        _ => const <String, Object>{},
      },
    },
  };
}

const _skiSources = {'pistes', 'steepness', 'lifts', 'stations', 'junctions'};

/// [layer] pale and thin when it shows pistes or lifts, else as it is. Names stay
/// readable: they say which piste a track was on.
Map<String, Object?> _faded(Map<String, Object?> layer) {
  if (!_skiSources.contains(layer['source'])) return layer;
  final isRim = '${layer['id']}'.endsWith('-rims');
  final paint = (layer['paint'] as Map?)?.cast<String, Object?>() ?? const {};
  return {
    ...layer,
    'paint': {
      ...paint,
      ...switch (layer['type']) {
        'line' => {
          'line-width': _scaled(paint['line-width'], 0.6),
          'line-opacity': isRim ? 0 : 0.45,
        },
        'fill' => {'fill-opacity': 0.12},
        'circle' => {'circle-opacity': 0.45, 'circle-stroke-opacity': 0.45},
        // Signs keep their ground, arrows go.
        'symbol' when layer['id'] == 'piste-numbers' => {'icon-opacity': 0.7},
        'symbol' => {'icon-opacity': 0, 'text-opacity': 0.8},
        _ => const <String, Object>{},
      },
    },
  };
}

/// All sizes of a [_byZoom] times [factor].
Object? _scaled(Object? size, double factor) => switch (size) {
  num() => size * factor,
  ['interpolate', final kind, final by, ...final stops] => [
    'interpolate',
    kind,
    by,
    for (final (i, stop) in stops.indexed)
      i.isEven
          ? stop
          : stop is num
          ? stop * factor
          : ['*', factor, stop],
  ],
  _ => size,
};

/// Grows with the zoom level: pairs of zoom and size.
List<Object> _byZoom(List<Object> stops) => [
  'interpolate',
  ['exponential', 1.5],
  ['zoom'],
  ...stops,
];

const _name = [
  'coalesce',
  ['get', 'name:latin'],
  ['get', 'name'],
];

Map<String, Object> _halo(_Land c, String color, [double width = 1.6]) => {
  'text-color': color,
  'text-halo-color': c.halo,
  'text-halo-width': width,
};

List<Map<String, Object?>> _landscape(_Land c, bool dark) => [
  {
    'id': 'snow',
    'type': 'background',
    'paint': {'background-color': c.snow},
  },
  {
    'id': 'wood',
    'type': 'fill',
    'source': 'land',
    'source-layer': 'landcover',
    'filter': [
      '==',
      ['get', 'class'],
      'wood',
    ],
    'paint': {'fill-color': c.wood, 'fill-antialias': false},
  },
  {
    'id': 'hills',
    'type': 'hillshade',
    'source': 'terrain',
    'paint': {
      'hillshade-exaggeration': dark ? 0.6 : 0.42,
      'hillshade-shadow-color': c.shadow,
      'hillshade-highlight-color': c.highlight,
      'hillshade-accent-color': c.shadow,
      'hillshade-illumination-direction': 315,
    },
  },
  {
    'id': 'water',
    'type': 'fill',
    'source': 'land',
    'source-layer': 'water',
    'paint': {'fill-color': c.water},
  },
  {
    'id': 'streams',
    'type': 'line',
    'source': 'land',
    'source-layer': 'waterway',
    'minzoom': 12,
    'paint': {
      'line-color': c.water,
      'line-width': _byZoom([12, 0.6, 16, 2.5]),
    },
  },
  {
    'id': 'buildings',
    'type': 'fill',
    'source': 'land',
    'source-layer': 'building',
    'minzoom': 13.5,
    'paint': {'fill-color': c.building},
  },
  for (final rim in [true, false])
    {
      'id': rim ? 'road-rims' : 'roads',
      'type': 'line',
      'source': 'land',
      'source-layer': 'transportation',
      'filter': [
        'match',
        ['get', 'class'],
        ['motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'minor', 'service'],
        true,
        false,
      ],
      'layout': {'line-cap': 'round', 'line-join': 'round'},
      'paint': {
        'line-color': rim ? c.roadRim : c.road,
        'line-width': [
          'interpolate',
          ['exponential', 1.5],
          ['zoom'],
          9,
          _roadWidth(rim ? 1.0 : 0.0, 0.5, 0.2),
          13,
          _roadWidth(rim ? 1.4 : 0.0, 3, 1),
          17,
          _roadWidth(rim ? 2.0 : 0.0, 14, 6),
        ],
      },
    },
];

List<Object> _roadWidth(double rim, num main, num small) => [
  'match',
  ['get', 'class'],
  ['motorway', 'trunk', 'primary', 'secondary'],
  main + rim,
  small + rim,
];

const _isLine = [
  '==',
  ['get', 'area'],
  false,
];
const _isMarked = [
  '==',
  ['get', 'marked'],
  true,
];

List<Map<String, Object?>> _skiArea(_Land c, bool dark) {
  const round = {'line-cap': 'round', 'line-join': 'round'};
  final width = _byZoom([10, 0.9, 12.5, 1.8, 14, 2.7, 16, 5]);
  return [
    {
      'id': 'highlight',
      'type': 'line',
      'source': 'highlight',
      'layout': round,
      'paint': {
        'line-color': hex(SkiColors.go),
        'line-width': _byZoom([10, 8, 14, 18, 16, 26]),
      },
    },
    {
      'id': 'piste-areas',
      'type': 'fill',
      'source': 'pistes',
      'filter': [
        '==',
        ['get', 'area'],
        true,
      ],
      'paint': {
        'fill-color': ['get', 'color'],
        'fill-opacity': 0.16,
      },
    },
    {
      'id': 'piste-rims',
      'type': 'line',
      'source': 'pistes',
      'filter': _isLine,
      'layout': round,
      'paint': {
        'line-color': ['get', 'casing'],
        'line-width': _byZoom([10, 1.6, 12.5, 3, 14, 4.2, 16, 7]),
        // At night the rim is all one sees of a black piste.
        'line-opacity': dark ? 1 : 0.75,
      },
    },
    {
      'id': 'pistes',
      'type': 'line',
      'source': 'pistes',
      'filter': ['all', _isLine, _isMarked],
      'layout': round,
      'paint': {
        'line-color': ['get', 'color'],
        'line-width': width,
      },
    },
    {
      'id': 'ski-routes',
      'type': 'line',
      'source': 'pistes',
      'filter': [
        'all',
        _isLine,
        ['!', _isMarked],
      ],
      'layout': {'line-join': 'round'},
      'paint': {
        'line-color': ['get', 'color'],
        'line-width': width,
        'line-dasharray': [2.2, 1.6],
      },
    },
    {
      'id': 'steepness',
      'type': 'line',
      'source': 'steepness',
      'layout': round,
      'paint': {
        'line-color': ['get', 'color'],
        'line-width': width,
      },
    },
    // Heads beside thin lines, chevrons inside wide ones.
    for (final wide in [false, true])
      {
        'id': wide ? 'arrows' : 'arrow-heads',
        'type': 'symbol',
        'source': 'pistes',
        'filter': _isLine,
        'minzoom': wide ? 14.7 : 11.5,
        if (!wide) 'maxzoom': 14.7,
        'layout': {
          'symbol-placement': 'line',
          'symbol-spacing': wide
              ? 110
              : [
                  'step',
                  ['zoom'],
                  130,
                  13,
                  100,
                ],
          'icon-image': wide ? arrowImage : ['get', 'head'],
          'icon-size': wide ? _byZoom([14.7, 0.6, 16, 0.9]) : _byZoom([11.5, 0.55, 14.7, 0.95]),
          'icon-padding': wide ? 2 : 4,
          'icon-rotation-alignment': 'map',
        },
      },
    {
      'id': 'lift-rims',
      'type': 'line',
      'source': 'lifts',
      'layout': round,
      'paint': {
        'line-color': c.halo,
        'line-width': _byZoom([10, 1.8, 14, 3.6, 16, 5.5]),
      },
    },
    {
      'id': 'lifts',
      'type': 'line',
      'source': 'lifts',
      'layout': round,
      'paint': {
        'line-color': c.lift,
        'line-width': _byZoom([10, 0.7, 14, 1.5, 16, 2.4]),
      },
    },
    {
      'id': 'stations',
      'type': 'circle',
      'source': 'stations',
      'minzoom': 12,
      'paint': {
        'circle-color': c.halo,
        'circle-radius': _byZoom([12, 1.2, 14, 2.6, 16, 4.5]),
        'circle-stroke-color': c.lift,
        'circle-stroke-width': _byZoom([12, 0.8, 14, 1.5, 16, 2.2]),
      },
    },
    {
      'id': 'junctions',
      'type': 'circle',
      'source': 'junctions',
      'minzoom': junctionsMinZoom,
      'paint': {
        'circle-color': c.halo,
        'circle-radius': _byZoom([14, 2.6, 16, 4.5]),
        'circle-stroke-color': c.lift,
        'circle-stroke-width': _byZoom([14, 1.5, 16, 2.2]),
      },
    },
    for (final rim in [true, false])
      {
        'id': rim ? 'track-rim' : 'track',
        'type': 'line',
        'source': 'track',
        'layout': round,
        'paint': {
          'line-color': ['get', rim ? 'casing' : 'color'],
          'line-width': _byZoom([
            for (final (zoom, width)
                in rim
                    ? const [(10, 4), (14, 6.5), (16, 8)]
                    : const [(10, 2.2), (14, 3.6), (16, 5)]) ...[
              zoom,
              [
                '*',
                width,
                ['get', 'width'],
              ],
            ],
          ]),
        },
      },
  ];
}

List<Map<String, Object?>> _labels(_Land c, bool dark) => [
  {
    'id': 'peaks',
    'type': 'symbol',
    'source': 'land',
    'source-layer': 'mountain_peak',
    'minzoom': 11,
    'layout': {
      'text-field': [
        'concat',
        '▲\n',
        _name,
        [
          'case',
          ['has', 'ele'],
          [
            'concat',
            '\n',
            [
              'to-string',
              ['get', 'ele'],
            ],
            ' m',
          ],
          '',
        ],
      ],
      'text-font': mapFontRegular,
      'text-size': 12,
      'text-max-width': 8,
    },
    'paint': _halo(c, c.text),
  },
  {
    'id': 'restaurants',
    'type': 'symbol',
    'source': 'land',
    'source-layer': 'poi',
    'minzoom': 14,
    'filter': [
      'match',
      ['get', 'class'],
      ['restaurant', 'lodging', 'bar', 'cafe', 'fast_food'],
      true,
      false,
    ],
    'layout': {
      'text-field': _name,
      'text-font': mapFontRegular,
      'text-size': 12,
      'text-max-width': 8,
    },
    'paint': _halo(c, dark ? '#e2b98a' : '#7a4a12'),
  },
  {
    'id': 'places',
    'type': 'symbol',
    'source': 'land',
    'source-layer': 'place',
    'filter': [
      'match',
      ['get', 'class'],
      ['city', 'town', 'village', 'hamlet'],
      true,
      false,
    ],
    'layout': {
      'text-field': _name,
      'text-font': mapFontBold,
      'text-size': [
        'match',
        ['get', 'class'],
        ['city', 'town'],
        17,
        'village',
        15,
        12,
      ],
    },
    'paint': _halo(c, c.text, 2),
  },
  {
    'id': 'piste-names',
    'type': 'symbol',
    'source': 'piste-names',
    'minzoom': 14.3,
    'layout': _alongLine(12.5, 400),
    'paint': {
      'text-color': ['get', 'color'],
      'text-halo-color': c.halo,
      'text-halo-width': 1.8,
    },
  },
  {
    'id': 'lift-names',
    'type': 'symbol',
    'source': 'lifts',
    'filter': [
      '==',
      ['get', 'named'],
      true,
    ],
    'minzoom': 12.6,
    'layout': _alongLine(12.5, 360),
    'paint': _halo(c, c.liftText, 1.8),
  },
  {
    'id': 'piste-numbers',
    'type': 'symbol',
    'source': 'pistes',
    'filter': [
      'all',
      _isLine,
      [
        '!=',
        ['get', 'number'],
        '',
      ],
    ],
    'minzoom': 12.6,
    'layout': {
      'symbol-placement': 'line',
      'symbol-spacing': 420,
      'icon-image': ['get', 'sign'],
      'icon-rotation-alignment': 'viewport',
      'icon-size': _byZoom([12, 0.8, 14.5, 1]),
      'icon-padding': 3,
      'text-field': ['get', 'number'],
      'text-font': mapFontBold,
      'text-size': _byZoom([12, 8.5, 14.5, 10.5]),
      'text-rotation-alignment': 'viewport',
      'text-max-angle': 180,
      'text-padding': 3,
    },
    'paint': {'text-color': '#ffffff'},
  },
  for (final toilets in [true, false])
    {
      'id': toilets ? 'toilets' : 'huts',
      'type': 'symbol',
      'source': 'huts',
      'minzoom': toilets ? toiletsMinZoom : placesMinZoom,
      'filter': [
        '==',
        ['get', 'toilets'],
        toilets,
      ],
      'layout': {
        'icon-image': ['get', 'icon'],
        'icon-size': _byZoom([13, 0.75, 15, 1]),
        'icon-padding': 1,
        'text-field': [
          'step',
          ['zoom'],
          '',
          14,
          ['get', 'name'],
        ],
        'text-font': mapFontBold,
        'text-size': 13,
        'text-max-width': 8,
        'text-anchor': 'top',
        'text-offset': [0, 1.1],
        'text-optional': true,
      },
      'paint': _halo(c, dark ? '#e2b98a' : hex(placeColor), 2),
    },
  {
    'id': 'own-places',
    'type': 'symbol',
    'source': 'own-places',
    'layout': {
      'icon-image': ownPlaceImage,
      'icon-allow-overlap': true,
      'text-field': [
        'step',
        ['zoom'],
        '',
        12,
        ['get', 'name'],
      ],
      'text-font': mapFontBold,
      'text-size': 13,
      'text-max-width': 8,
      'text-anchor': 'top',
      'text-offset': [0, 1.1],
      'text-optional': true,
    },
    'paint': _halo(c, c.liftText, 2.2),
  },
];

/// Names beside straight lines.
Map<String, Object> _alongLine(num size, num spacing) => {
  'symbol-placement': 'line',
  'symbol-spacing': spacing,
  'text-field': ['get', 'name'],
  'text-font': mapFontBold,
  'text-size': size,
  'text-letter-spacing': 0.04,
  'text-offset': [0, -0.85],
  'text-max-angle': 20,
  'text-padding': 4,
};

List<Map<String, Object?>> _people(_Land c, bool dark) => [
  for (final casing in [true, false])
    {
      'id': casing ? 'trails-casing' : 'trails',
      'type': 'line',
      'source': 'people',
      'filter': ['has', 'trail'],
      'layout': {'line-cap': 'round', 'line-join': 'round'},
      'paint': {
        'line-color': casing ? c.halo : ['get', 'trail'],
        'line-width': casing ? 6 : 3,
        'line-opacity': casing ? 0.8 : 1,
        if (!casing) 'line-dasharray': [0.1, 2],
      },
    },
  {
    'id': 'last-seen',
    'type': 'circle',
    'source': 'people',
    'filter': ['has', 'seen'],
    'paint': {
      'circle-color': ['get', 'seen'],
      'circle-opacity': 0.5,
      'circle-radius': 6,
      'circle-stroke-color': c.halo,
      'circle-stroke-width': 3,
    },
  },
  {
    'id': 'spot',
    'type': 'circle',
    'source': 'spot',
    'paint': {
      'circle-color': hex(SkiColors.go),
      'circle-radius': 9,
      'circle-stroke-color': hex(SkiColors.onGo),
      'circle-stroke-width': 4,
    },
  },
  {
    'id': 'me',
    'type': 'circle',
    'source': 'me',
    'paint': {
      'circle-color': ['get', 'color'],
      'circle-radius': 9,
      'circle-stroke-color': '#ffffff',
      'circle-stroke-width': 4,
    },
  },
  {
    'id': 'meet',
    'type': 'symbol',
    'source': 'meet',
    'layout': {
      'icon-image': meetImage,
      'icon-anchor': 'bottom',
      'icon-allow-overlap': true,
      'icon-ignore-placement': true,
      'text-field': ['get', 'label'],
      'text-font': mapFontBold,
      'text-size': 14,
      'text-anchor': 'top',
      'text-offset': [0, 0.4],
      'text-optional': true,
    },
    'paint': _halo(c, c.liftText, 2.2),
  },
  {
    'id': 'people',
    'type': 'symbol',
    'source': 'people',
    'filter': ['has', 'icon'],
    'layout': {
      'icon-image': ['get', 'icon'],
      'icon-anchor': [
        'coalesce',
        ['get', 'anchor'],
        'center',
      ],
      'icon-allow-overlap': true,
      'icon-ignore-placement': true,
      'symbol-sort-key': ['get', 'order'],
    },
    'paint': {
      'icon-opacity': [
        'coalesce',
        ['get', 'opacity'],
        1,
      ],
    },
  },
  {
    'id': 'people-names',
    'type': 'symbol',
    'source': 'people',
    'minzoom': 12,
    'filter': ['has', 'label'],
    'layout': {
      'text-field': ['get', 'label'],
      'text-font': mapFontBold,
      'text-size': 13,
      'text-anchor': 'top',
      'text-offset': [
        'case',
        ['has', 'seen'],
        [
          'literal',
          [0, 0.75],
        ],
        [
          'literal',
          [0, 1.55],
        ],
      ],
      'text-allow-overlap': true,
      'text-ignore-placement': true,
    },
    'paint': _halo(c, c.liftText, 2.2),
  },
];
