import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../services.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'hand_moves.dart';
import 'last_picture.dart';
import 'map_camera.dart';
import 'map_hit.dart';
import 'map_icons.dart';
import 'map_scene.dart';
import 'map_style.dart';
import 'place_sign.dart';

/// Moves a [SkiMapView] from outside.
class SkiMapController {
  MapMover? _mover;

  // Called by whatever draws the map.
  void attach(MapMover mover) => _mover = mover;
  void detach(MapMover mover) {
    if (_mover == mover) _mover = null;
  }

  void fit(List<GeoPoint> points, {EdgeInsets padding = const EdgeInsets.all(48)}) =>
      _mover?.fit(points, padding);

  void moveTo(GeoPoint point, {double minZoom = 14.5}) => _mover?.moveTo(point, minZoom);

  /// Moves the map only when [point] is about to leave its part inside [padding].
  void keepInView(GeoPoint point, {EdgeInsets padding = EdgeInsets.zero}) =>
      _mover?.keepInView(point, padding);

  /// The phone's own position as the map knows it.
  Future<GeoPoint?> myLocation() async => _mover?.myLocation();
}

abstract class MapMover {
  void fit(List<GeoPoint> points, EdgeInsets padding);
  void moveTo(GeoPoint point, double minZoom);
  void keepInView(GeoPoint point, EdgeInsets padding);
  Future<GeoPoint?> myLocation();
}

/// How far around a tap things still count as touched.
const fingerPx = 26.0;

/// The map with everything on it. Knows nothing about tabs or panels.
class SkiMapView extends StatelessWidget {
  const SkiMapView({
    super.key,
    required this.scene,
    required this.initialFit,
    this.controller,
    this.padding = const EdgeInsets.all(40),
    this.onTap,
    this.onTapAt,
    this.onLongPress,
    this.onMoved,
    this.onPanned,
    this.nativeLocation = false,
    this.keepsDrags = false,
    this.faded = false,
  });

  final MapScene scene;

  /// Shown when the map opens, inside [padding].
  final List<GeoPoint> initialFit;
  final SkiMapController? controller;
  final EdgeInsets padding;
  final void Function(MapHit? hit)? onTap;

  /// Every tap: the place, and how many metres around it a finger covers.
  final void Function(GeoPoint at, double reachM)? onTapAt;
  final void Function(GeoPoint at)? onLongPress;

  /// The map came to rest looking at this place.
  final void Function(GeoPoint center)? onMoved;

  /// Somebody moves or zooms the map by hand.
  final VoidCallback? onPanned;

  /// Show the phone's own location dot. Needs the location permission.
  final bool nativeLocation;

  /// Every drag moves the map, also where a page around it could be swiped.
  final bool keepsDrags;

  /// Pistes and lifts set back, so that a recorded track stands out.
  final bool faded;

  /// Draws the map without the native view, which does not exist in tests.
  static Widget Function(SkiMapView view)? surfaceOverride;

  @override
  Widget build(BuildContext context) => HandMoves(
    onMove: onPanned,
    child:
        surfaceOverride?.call(this) ??
        LayoutBuilder(
          builder: (context, box) =>
              _MapLibreSurface(view: this, size: box.biggest, dark: context.isDark),
        ),
  );
}

class _MapLibreSurface extends StatefulWidget {
  const _MapLibreSurface({required this.view, required this.size, required this.dark});

  final SkiMapView view;
  final Size size;
  final bool dark;

  @override
  State<_MapLibreSurface> createState() => _MapLibreSurfaceState();
}

class _MapLibreSurfaceState extends State<_MapLibreSurface> implements MapMover {
  late final MapCamera _initial = MapCamera.fit(
    widget.view.initialFit,
    widget.size,
    padding: widget.view.padding,
  );
  late final _tiles = context.services.offlineMap.view.value.tiles;
  late String _style = _buildStyle();
  String _buildStyle() => buildMapStyle(dark: widget.dark, tiles: _tiles, faded: widget.view.faded);
  MapLibreMapController? _map;

  /// Where to go as soon as there is a map.
  CameraPosition? _next;
  bool _styleReady = false;
  final Map<String, Object?> _sent = {};
  final Set<String> _images = {};
  Future<void> _sending = Future.value();

  /// A layer that shows nothing; switching it makes the map draw once more.
  static const _redrawLayer = 'redraw';
  bool _redrawOn = true;
  Timer? _redraw;
  final _last = LastPicture();
  bool _hasTags = false;
  Timer? _arrival;
  bool get _moving => _arrival?.isActive ?? false;

  @override
  void initState() {
    super.initState();
    widget.view.controller?.attach(this);
  }

  @override
  void didUpdateWidget(_MapLibreSurface old) {
    super.didUpdateWidget(old);
    if (old.dark != widget.dark) {
      _style = _buildStyle();
      _styleReady = false;
    }
    if (old.view.controller != widget.view.controller) {
      old.view.controller?.detach(this);
      widget.view.controller?.attach(this);
    }
    _queueUpdate();
  }

  @override
  void dispose() {
    _redraw?.cancel();
    _arrival?.cancel();
    widget.view.controller?.detach(this);
    super.dispose();
  }

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null) return;
    _sent.clear();
    _images.clear();
    _hasTags = false;
    await map.addImage(arrowImage, await arrowIcon(), false, mapIconScale);
    for (final d in Difficulty.values) {
      final color = difficultyColor(d, dark: widget.dark);
      final casing = difficultyCasing(d, dark: widget.dark);
      final id = hex(color);
      if (!_images.add(id)) continue;
      await map.addImage(pisteHeadImage(id), await headIcon(color, casing), false, mapIconScale);
      for (var n = 1; n <= pisteSignWidths; n++) {
        final sign = await signIcon(color, casing, n);
        await map.addImage(pisteSignImage(id, n), sign, false, mapIconScale);
      }
    }
    await map.addImage(meetImage, await meetIcon(), false, mapIconScale);
    for (final kind in PlaceKind.values) {
      final sign = await placeSign(kind, dark: widget.dark);
      await map.addImage(placeImage(kind), sign, false, mapIconScale);
    }
    await map.addBackgroundLayer(
      _redrawLayer,
      const BackgroundLayerProperties(backgroundOpacity: 0),
    );
    _redrawOn = true;
    _last.changed();
    _styleReady = true;
    _queueUpdate();
  }

  /// One update after the other, so that newer data never overtakes older.
  void _queueUpdate() => _sending = _sending.then((_) => _update()).catchError((Object _) {
    // The style was replaced meanwhile; everything is sent again once it loads.
    _sent.clear();
  });

  Future<void> _update() async {
    final map = _map;
    if (map == null || !_styleReady || !mounted) return;
    final scene = widget.view.scene;
    final dark = widget.dark;
    for (final person in scene.people) {
      if (!_images.add(person.icon)) continue;
      await map.addImage(person.icon, await personIcon(person, dark: dark), false, mapIconScale);
    }
    for (final tag in scene.tags) {
      if (!_images.add(tag.icon)) continue;
      await map.addImage(tag.icon, await tagIcon(tag), false, mapIconScale);
    }
    if (scene.tags.isNotEmpty && !_hasTags) await _addTagLayer(map);
    final sources = scene.sources(dark: dark);
    final news = {
      for (final MapEntry(key: id, value: key) in scene.keys.entries)
        if (id != tagSource || _hasTags)
          if (!_sent.containsKey(id) || _sent[id] != key) id: key,
    };
    Future<void> send(String id, Object? data) async {
      await map.setGeoJsonSource(id, (data! as Map).cast<String, dynamic>());
      _last.changed();
      _sent[id] = news[id];
    }

    final slow = {
      for (final id in news.keys)
        if (_slowSources.contains(id)) id: _worked(scene, id, dark: dark),
    };
    for (final id in news.keys) {
      if (!slow.containsKey(id)) await send(id, sources[id]!());
    }
    for (final MapEntry(key: id, value: data) in slow.entries) {
      final ready = await data;
      if (!mounted || !_styleReady || widget.dark != dark) return;
      // Another area or other colours by now: the next update brings them.
      if (widget.view.scene.keys[id] != news[id]) continue;
      await send(id, ready);
    }
    if (news.isNotEmpty) _drawOnceMore();
  }

  Future<void> _addTagLayer(MapLibreMapController map) async {
    await map.addGeoJsonSource(tagSource, {'type': 'FeatureCollection', 'features': <Object>[]});
    await map.addSymbolLayer(
      tagSource,
      tagSource,
      const SymbolLayerProperties(
        iconImage: ['get', 'icon'],
        iconPadding: 2,
        symbolSortKey: ['get', 'order'],
      ),
      enableInteraction: false,
    );
    _hasTags = true;
  }

  /// A texture view shows a still map one frame late (flutter-maplibre-gl #1258),
  /// so a friend's new position would only appear with the next change.
  void _drawOnceMore() {
    _redraw?.cancel();
    // Late enough for the new data to be in the frame before.
    _redraw = Timer(const Duration(milliseconds: 500), _switchRedrawLayer);
  }

  void _switchRedrawLayer() {
    if (!_styleReady || !mounted) return;
    _redrawOn = !_redrawOn;
    _map?.setLayerVisibility(_redrawLayer, _redrawOn).ignore();
  }

  /// Many lines or slow tiles are ready long after they were sent.
  void _loaded() {
    if (_styleReady && _last.loaded()) _switchRedrawLayer();
  }

  CameraPosition _position(MapCamera c) =>
      CameraPosition(target: LatLng(c.center.lat, c.center.lon), zoom: c.zoom);

  void _go(MapCamera camera) {
    final to = _position(camera);
    final map = _map;
    if (map == null) {
      _next = to;
    } else {
      unawaited(map.animateCamera(CameraUpdate.newCameraPosition(to)));
      // The camera only knows its new place once it has arrived.
      _arrival?.cancel();
      _arrival = Timer(const Duration(milliseconds: 350), () {});
    }
  }

  void _created(MapLibreMapController map) {
    _map = map;
    if (_next case final to?) unawaited(map.moveCamera(CameraUpdate.newCameraPosition(to)));
  }

  @override
  void fit(List<GeoPoint> points, EdgeInsets padding) {
    if (points.isEmpty) return;
    final camera = MapCamera.fit(points, widget.size, padding: padding);
    _go(camera);
  }

  @override
  void moveTo(GeoPoint point, double minZoom) {
    final zoom = math.max(_map?.cameraPosition?.zoom ?? 0, minZoom);
    // Centre in the part of the map that no panel covers.
    final camera = MapCamera.fit([point], widget.size, padding: widget.view.padding, maxZoom: zoom);
    _go(camera);
  }

  @override
  void keepInView(GeoPoint point, EdgeInsets padding) {
    final now = _map?.cameraPosition;
    if (now == null || _moving) return;
    final camera = MapCamera(GeoPoint(now.target.latitude, now.target.longitude), now.zoom);
    if (camera.shows(point, widget.size, padding: padding)) return;
    _go(MapCamera.fit([point], widget.size, padding: padding, maxZoom: now.zoom));
  }

  @override
  Future<GeoPoint?> myLocation() async {
    if (!widget.view.nativeLocation) return null;
    final at = await _map?.requestMyLocationLatLng();
    return at == null ? null : GeoPoint(at.latitude, at.longitude);
  }

  void _tap(math.Point<double> _, LatLng at) {
    final camera = _map?.cameraPosition ?? _position(_initial);
    final here = MapCamera(GeoPoint(at.latitude, at.longitude), camera.zoom);
    final reachM = here.metersPerPixel * fingerPx;
    widget.view.onTap?.call(hitTest(widget.view.scene, here.center, reachM, zoom: here.zoom));
    widget.view.onTapAt?.call(here.center, reachM);
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    return MapLibreMap(
      styleString: _style,
      gestureRecognizers: {if (view.keepsDrags) const Factory(EagerGestureRecognizer.new)},
      initialCameraPosition: _position(_initial),
      onMapCreated: _created,
      // The default surface is built anew, white at first, whenever the app comes
      // back from one of Android's own dialogs.
      androidView: const AndroidMapView(surface: AndroidMapSurface.textureView),
      onStyleLoadedCallback: _onStyleLoaded,
      trackCameraPosition: true,
      onMapClick: view.onTap == null && view.onTapAt == null ? null : _tap,
      onMapLongClick: view.onLongPress == null
          ? null
          : (_, at) => view.onLongPress!(GeoPoint(at.latitude, at.longitude)),
      onMapIdle: _loaded,
      onCameraIdle: () {
        _last.changed();
        final at = _map?.cameraPosition?.target;
        if (at != null) view.onMoved?.call(GeoPoint(at.latitude, at.longitude));
      },
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      compassEnabled: false,
      // Shown by the app itself, where no panel covers it.
      attributionEnabled: false,
      minMaxZoomPreference: const MinMaxZoomPreference(5, 18),
      myLocationEnabled: view.nativeLocation,
      myLocationStyle: MyLocationStyle(
        fillColor: memberColor(view.scene.meColor),
        bearingColor: memberColor(view.scene.meColor),
      ),
    );
  }
}

/// They take a second or more for a large map, too long to hold up the screen.
const _slowSources = {'pistes', 'steepness', 'piste-names'};

/// Kept for the next page with a map on it.
final _made = Expando<Map<Object, Future<Object?>>>();

Future<Object?> _worked(MapScene scene, String id, {required bool dark}) {
  final MapScene(:skiMap, :coloring, :steepness) = scene;
  final made = _made[skiMap] ??= {};
  final key = (id, scene.keys[id], dark);
  Future<Object?> work() async {
    try {
      return await compute(_work, (
        scene: MapScene(skiMap: skiMap, coloring: coloring, steepness: steepness),
        dark: dark,
        id: id,
      ));
    } catch (_) {
      made.remove(key); // Or the map would stay empty until the next start.
      rethrow;
    }
  }

  return made[key] ??= work();
}

Object? _work(({MapScene scene, bool dark, String id}) input) =>
    input.scene.sources(dark: input.dark)[input.id]!();
