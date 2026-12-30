import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:ski_core/ski_core.dart';
import 'package:web/web.dart' as web;

import 'dom.dart';
import 'icons.dart';
import 'scene.dart';
import 'status.dart';

@JS('JSON.parse')
external JSAny? _parse(String json);

JSObject _js(Object? value) => _parse(jsonEncode(value))! as JSObject;

@JS('maplibregl.setWorkerUrl')
external void _setWorkerUrl(String url);

@JS('maplibregl.Map')
extension type _Map._(JSObject _) implements JSObject {
  external _Map(JSObject options);
  external void on(String event, JSFunction listener);
  external void setStyle(JSObject style);
  external bool hasImage(String id);
  external void addImage(String id, web.ImageData image, JSObject options);
  external _Source? getSource(String id);
  external void easeTo(JSObject options);
  external void fitBounds(JSObject bounds, JSObject options);
  external double getZoom();
  external void resize();
  external JSArray<JSObject> queryRenderedFeatures(JSArray<JSAny> box, JSObject options);
  external _Handler get touchZoomRotate;
  external _Handler get keyboard;
}

extension type _Source._(JSObject _) implements JSObject {
  external void setData(JSAny data);
}

extension type _Handler._(JSObject _) implements JSObject {
  external void disableRotation();
}

/// Space at the edges of the map that is covered by the panel.
typedef Covered = ({double left, double top, double right, double bottom});

/// The map with the look of the app. Everything may be set at any time; it is drawn as
/// soon as the map is ready.
class FriendMap {
  FriendMap(this._base, this._styles, {required this.onPerson, required this.onDragged}) {
    _setWorkerUrl('${_base}maplibre-gl-worker.js');
    _dark.addEventListener('change', ((web.Event _) => _restyle()).toJS);
    _map = _Map(
      _js({
        'container': 'map',
        'center': [10.5, 47.0],
        'zoom': 6,
        'minZoom': 5,
        'maxZoom': 18,
        'attributionControl': false,
        'dragRotate': false,
        'pitchWithRotate': false,
        'touchPitch': false,
        'maxPitch': 0,
      })..['style'] = _style(),
    );
    _map.touchZoomRotate.disableRotation();
    _map.keyboard.disableRotation();
    _map
      ..on('style.load', ((JSAny? _) => unawaited(_ready())).toJS)
      ..on('dragstart', ((JSAny? _) => onDragged()).toJS)
      ..on('click', _tapped.toJS);
  }

  final String _base;

  /// `map_style.json`, written from the style of the app.
  final Map<String, Object?> _styles;
  final void Function(String memberId) onPerson;
  final void Function() onDragged;

  final _dark = web.window.matchMedia('(prefers-color-scheme: dark)');
  late final _Map _map;
  bool _styled = false;
  SkiMap _ski = SkiMap.empty();
  List<FriendView> _friends = const [];
  final Map<String, String> _wanted = {};
  final Map<String, String> _shown = {};

  Map<String, Object?> get _theme =>
      _styles[_dark.matches ? 'dark' : 'light']! as Map<String, Object?>;

  /// The style of the app plus the numbered stops of the route.
  JSObject _style() {
    final style = _theme['style']! as Map<String, Object?>;
    final layers = style['layers']! as List<Object?>;
    final before = layers.indexWhere((l) => (l! as Map)['id'] == 'meet');
    return _js({
      ...style,
      'sources': {
        ...style['sources']! as Map<String, Object?>,
        'stops': {'type': 'geojson', 'data': collection(const [])},
      },
      'layers': [
        ...layers.take(before),
        {
          'id': 'stops',
          'type': 'circle',
          'source': 'stops',
          'paint': {
            'circle-color': '#0e1a24',
            'circle-radius': 11,
            'circle-stroke-color': '#ffc800',
            'circle-stroke-width': 2.5,
          },
        },
        {
          'id': 'stop-numbers',
          'type': 'symbol',
          'source': 'stops',
          'layout': {
            'text-field': ['get', 'number'],
            'text-font': ['Noto Sans Bold'],
            'text-size': 13,
            'text-allow-overlap': true,
            'text-ignore-placement': true,
          },
          'paint': {'text-color': '#ffffff'},
        },
        for (final layer in layers.skip(before).cast<Map<String, Object?>>())
          // A name takes the place of the meeting point's label instead of covering it.
          layer['id'] == 'people-names'
              ? {
                  ...layer,
                  'layout': {...layer['layout']! as Map, 'text-ignore-placement': false},
                }
              : layer,
      ],
    });
  }

  void _restyle() {
    _styled = false;
    _map.setStyle(_style());
  }

  Future<void> _ready() async {
    await loadIconFont();
    _shown.clear();
    _image('arrow', arrowIcon);
    _image('meet', meetIcon);
    for (final d in Difficulty.values) {
      final colors = pisteColors(_theme['pistes']! as Map<String, Object?>, d);
      _image(pisteHeadImage(colors.color), () => headIcon(colors));
      for (var n = 1; n <= pisteSignWidths; n++) {
        _image(pisteSignImage(colors.color, n), () => signIcon(colors, n));
      }
    }
    _styled = true;
    _setSki();
    _setPeople();
    _flush();
  }

  void _image(String id, web.ImageData Function() draw) {
    if (!_map.hasImage(id)) _map.addImage(id, draw(), _js({'pixelRatio': iconScale}));
  }

  void _set(String source, GeoJson data) {
    _wanted[source] = jsonEncode(data);
    _flush();
  }

  /// Sends what changed since the last time.
  void _flush() {
    if (!_styled) return;
    _wanted.forEach((id, data) {
      if (_shown[id] == data) return;
      _map.getSource(id)?.setData(_parse(data)!);
      _shown[id] = data;
    });
  }

  set ski(SkiMap map) {
    _ski = map;
    if (_styled) _setSki();
  }

  void _setSki() => skiSources(_ski, _theme['pistes']! as Map<String, Object?>).forEach(_set);

  set friends(List<FriendView> friends) {
    _friends = friends;
    if (_styled) _setPeople();
  }

  void _setPeople() {
    for (final f in _friends) {
      if (f.at != null) _image(iconOf(f), () => personIcon(f, dark: _dark.matches));
    }
    _set('people', peopleSource(_friends));
  }

  set meet(MeetPoint? meet) => _set(
    'meet',
    collection([
      if (meet != null)
        point(meet.geo, {'label': meet.label.isEmpty ? '' : t.meetTitle(meet.label)}),
    ]),
  );

  void setRoute(List<List<GeoPoint>> lines, List<GeoPoint> places) {
    _set('highlight', collection([for (final l in lines) geoJsonLine(l)]));
    _set('stops', stopsSource(places));
  }

  void fit(List<GeoPoint> points, Covered covered) {
    if (points.isEmpty) return;
    var (south, west, north, east) = (90.0, 180.0, -90.0, -180.0);
    for (final p in points) {
      if (p.lat < south) south = p.lat;
      if (p.lat > north) north = p.lat;
      if (p.lon < west) west = p.lon;
      if (p.lon > east) east = p.lon;
    }
    _map.fitBounds(
      _js([
        [west, south],
        [east, north],
      ]),
      _js({
        'padding': {
          'left': covered.left + 56,
          'top': covered.top + 56,
          'right': covered.right + 56,
          'bottom': covered.bottom + 64,
        },
        'maxZoom': 14.2,
        'duration': 700,
      }),
    );
  }

  bool get isClose => _map.getZoom() >= 14;

  /// Brings [at] to the middle of the free part of the map.
  void moveTo(GeoPoint at, Covered covered, {bool closer = false, int ms = 700}) {
    _map.easeTo(
      _js({
        'center': [at.lon, at.lat],
        'offset': [(covered.left - covered.right) / 2, (covered.top - covered.bottom) / 2],
        'duration': ms,
        if (closer && !isClose) 'zoom': 14.4,
      }),
    );
  }

  void _tapped(JSObject event) {
    final at = event['point']! as JSObject;
    final x = (at['x']! as JSNumber).toDartDouble, y = (at['y']! as JSNumber).toDartDouble;
    final box = _js([
      [x - 14, y - 14],
      [x + 14, y + 14],
    ]);
    final hits = _map.queryRenderedFeatures(
      box as JSArray<JSAny>,
      _js({
        'layers': ['people'],
      }),
    );
    if (hits.toDart.isEmpty) return;
    final properties = hits[0]['properties']! as JSObject;
    onPerson((properties['id']! as JSString).toDart);
  }
}
