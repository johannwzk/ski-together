/// Shows several maps next to each other, to find out why something is missing on
/// a map: a mistake in our style shows up only in our maps, a weakness of the phone's
/// graphics in all of them. Started by the "Map check" workflow.
library;

import 'dart:convert';

import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/map/map_scene.dart';
import 'package:skitogether/ui/map/map_style.dart';
import 'package:skitogether/ui/map/map_tag.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/services.dart';

const _at = LatLng(47.0824, 10.4638);

/// One point with a name and nothing else.
final _simple = jsonEncode({
  'version': 8,
  'glyphs': 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
  'sources': {
    'a': {
      'type': 'geojson',
      'data': {
        'type': 'Feature',
        'properties': <String, Object>{},
        'geometry': {
          'type': 'Point',
          'coordinates': [_at.longitude, _at.latitude],
        },
      },
    },
  },
  'layers': [
    {
      'id': 'back',
      'type': 'background',
      'paint': {'background-color': '#ddeeff'},
    },
    {
      'id': 'dot',
      'type': 'circle',
      'source': 'a',
      'paint': {'circle-radius': 4},
    },
    {
      'id': 'name',
      'type': 'symbol',
      'source': 'a',
      'layout': {
        'text-field': 'Hello',
        'text-size': 24,
        'text-font': ['Noto Sans Bold'],
        'text-offset': [0, 1],
      },
    },
  ],
});

void main() => runApp(
  Services(
    services: DemoWorld(running: false).services,
    demo: true,
    toggleDemo: () {},
    child: const _Maps(),
  ),
);

class _Maps extends StatelessWidget {
  const _Maps();

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: SafeArea(
        child: GridView.count(
          crossAxisCount: 2,
          childAspectRatio: 0.78,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _named('1 known style', _map('https://tiles.openfreemap.org/styles/liberty')),
            _named('2 our style, no data', _map(buildMapStyle(dark: false))),
            _named('3 one word', _map(_simple)),
            _named('4 own location', _map(_simple, location: true)),
            _named('5 app', _ours(false)),
            _named('6 app, own location', _ours(true)),
          ],
        ),
      ),
    ),
  );
}

Widget _named(String name, Widget map) => Column(
  children: [
    Text(name),
    Expanded(child: map),
  ],
);

Widget _map(String style, {bool location = false}) => MapLibreMap(
  styleString: style,
  initialCameraPosition: const CameraPosition(target: _at, zoom: 13),
  myLocationEnabled: location,
);

Widget _ours(bool located) => SkiMapView(
  scene: MapScene(
    skiMap: demoSkiMap,
    people: const [
      MapPerson(id: 'a', name: 'Jonas', color: 0xF57C00, at: GeoPoint(47.079, 10.4685)),
      MapPerson(id: 'b', name: 'Lena', color: 0xD81B9A, at: GeoPoint(47.0765, 10.4722), old: true),
    ],
    me: located ? null : const GeoPoint(47.0805, 10.4665),
    meet: const GeoPoint(47.0745, 10.475),
    meetLabel: '12:40',
    tags: const [
      MapTag(at: GeoPoint(47.086, 10.464), title: '31', note: '10:42', color: Color(0xFFC62828)),
      MapTag(
        at: GeoPoint(47.088, 10.468),
        title: 'Medrigbahn',
        note: '10:51',
        color: Color(0xFF1B2A3A),
      ),
    ],
  ),
  initialFit: const [GeoPoint(47.0824, 10.4638), GeoPoint(47.0734, 10.4767)],
  nativeLocation: located,
);
