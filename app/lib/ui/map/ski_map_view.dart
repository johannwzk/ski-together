import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../services.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'crowds.dart';
import 'hand_moves.dart';
import 'last_picture.dart';
import 'map_camera.dart';
import 'map_hit.dart';
import 'map_icons.dart';
import 'map_people.dart';
import 'map_scene.dart';
import 'map_style.dart';
import 'phone_place.dart';
import 'place_sign.dart';

/// Moves a [SkiMapView] from outside, or whatever lies on top of it.
class SkiMapController {
  final _movers = <MapMover>[];

  /// The one that came last covers the others.
  MapMover? get _mover => _movers.lastOrNull;

  /// Where the map looks, while it moves too; null before there is a map.
  final camera = ValueNotifier<MapCamera?>(null);

  /// Where the phone is, while the map shows it and nothing is recorded. The first may be old.
  final phone = ValueNotifier<TrackPoint?>(null);

  // Called by whatever draws the map.
  void attach(MapMover mover) => _movers.add(mover);
  void detach(MapMover mover) => _movers.remove(mover);

  /// Shows all [points], never closer than [maxZoom].
  void fit(
    List<GeoPoint> points, {
    EdgeInsets padding = const EdgeInsets.all(48),
    double maxZoom = MapCamera.fitZoom,
  }) => _mover?.fit(points, padding, maxZoom);

  void moveTo(GeoPoint point, {double minZoom = 14.5}) => _mover?.moveTo(point, minZoom);

  /// Moves the map only when [point] is about to leave its part inside [padding].
  void keepInView(GeoPoint point, {EdgeInsets padding = EdgeInsets.zero}) =>
      _mover?.keepInView(point, padding);

  double? pixelsPerMetre(GeoPoint at) => _mover?.pixelsPerMetre(at);

  /// The phone's own position, or else what the first map that knows it says.
  Future<GeoPoint?> myLocation() async {
    if (phoneIsNew) return phone.value!.geo;
    for (final mover in [..._movers]) {
      if (await mover.myLocation() case final at?) return at;
    }
    return null;
  }

  bool get phoneIsNew {
    final time = phone.value?.time;
    return time != null && uiNow().difference(time) < const Duration(minutes: 1);
  }
}

abstract class MapMover {
  void fit(List<GeoPoint> points, EdgeInsets padding, double maxZoom);
  void moveTo(GeoPoint point, double minZoom);
  void keepInView(GeoPoint point, EdgeInsets padding);

  /// How far on the screen somebody moves there, about. Null when it is out of sight.
  double? pixelsPerMetre(GeoPoint at);
  Future<GeoPoint?> myLocation();
}

/// How far around a tap things still count as touched.
const fingerPx = 26.0;

/// How near the map goes to part people who seem to be in one place.
const partingZoom = 16.0;

/// The markers of a map stay as they are until it is nearer or further by this much.
const _sameZoom = 0.02;

/// The map with everything on it. Knows nothing about tabs or panels.
class SkiMapView extends StatelessWidget {
  const SkiMapView({
    super.key,
    required this.scene,
    required this.initialFit,
    this.people = const AlwaysStoppedAnimation(MapPeople.nobody),
    this.controller,
    this.padding = const EdgeInsets.all(40),
    this.onTap,
    this.onLongPress,
    this.onMoved,
    this.onPanned,
    this.nativeLocation = false,
    this.keepsDrags = false,
    this.faded = false,
  });

  final MapScene scene;

  /// Apart from the [scene], since they move all the time.
  final ValueListenable<MapPeople> people;

  /// Shown when the map opens, inside [padding].
  final List<GeoPoint> initialFit;
  final SkiMapController? controller;
  final EdgeInsets padding;
  final void Function(MapHit? hit)? onTap;

  /// The place, and how many metres around it a finger covers.
  final void Function(GeoPoint at, double reachM)? onLongPress;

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
    child: PhonePlace(
      wanted: nativeLocation,
      onFix: (fix) => controller?.phone.value = fix,
      child:
          surfaceOverride?.call(this) ??
          LayoutBuilder(
            builder: (context, box) =>
                _MapLibreSurface(view: this, size: box.biggest, dark: context.isDark),
          ),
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

  /// Where to go as soon as there is a map, or it is seen again.
  CameraPosition? _next;
  CameraPosition? get _now => _next ?? _map?.cameraPosition;
  bool _styleReady = false;
  Map<String, Object?> _sent = {};
  Set<String> _images = {};
  Future<void> _sending = Future.value();

  final _crowds = CrowdKeeper();
  Markers _markers = const Markers();
  double? _arrangedFor;

  /// What the map has, and whether it is about to get something newer.
  Markers? _sentMarkers;
  bool _markersWait = false;

  /// A layer that shows nothing; switching it makes the map draw once more.
  static const _redrawLayer = 'redraw';
  bool _redrawOn = true;
  Timer? _redraw;
  final _last = LastPicture();
  Timer? _arrival;
  bool get _moving => _arrival?.isActive ?? false;

  /// Under another page or on another tab. Two maps at work make the upper one
  /// very slow, so this one rests, with its last picture, until it is seen again.
  bool _covered = false;

  @override
  void initState() {
    super.initState();
    widget.view.controller?.attach(this);
    widget.view.people.addListener(_arrange);
    _arrange();
    _icons(dark: widget.dark).ignore(); // Ready when the style is.
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = !TickerMode.valuesOf(context).enabled;
    if (covered == _covered) return;
    _covered = covered;
    if (covered) {
      _map?.pauseMap().ignore();
    } else {
      _map?.resumeMap().ignore();
      _goToNext();
      _queueUpdate();
    }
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
    if (old.view.people != widget.view.people) {
      old.view.people.removeListener(_arrange);
      widget.view.people.addListener(_arrange);
      _arrange();
    }
    _queueUpdate();
  }

  @override
  void dispose() {
    _redraw?.cancel();
    _arrival?.cancel();
    widget.view.controller?.detach(this);
    widget.view.people.removeListener(_arrange);
    super.dispose();
  }

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null) return;
    // New ones, as an update for the style before may still be under way.
    _sent = {};
    _sentMarkers = null;
    _images = {};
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
  void _queueUpdate() => _queue(_update);

  void _queue(Future<void> Function() work) =>
      _sending = _sending.then((_) => work()).catchError((Object _) {
        // The style was replaced meanwhile; everything is sent again once it loads.
        _sent.clear();
        _sentMarkers = null;
      });

  MapCamera get _camera {
    final at = _map?.cameraPosition;
    return at == null
        ? _initial
        : MapCamera(GeoPoint(at.target.latitude, at.target.longitude), at.zoom);
  }

  Projection _projection(MapCamera camera) =>
      (at) => camera.project(at, widget.size);

  void _arrange() {
    final camera = _camera;
    _arrangedFor = camera.zoom;
    final markers = _crowds.arrange(widget.view.people.value, _projection(camera));
    if (markers == _markers) return;
    _markers = markers;
    if (_markersWait) return;
    _markersWait = true;
    _queue(() async {
      _markersWait = false;
      if (await _sendMarkers()) _drawOnceMore();
    });
  }

  Future<bool> _sendMarkers() async {
    final map = _map;
    final markers = _markers;
    if (map == null || !_styleReady || !mounted || _covered || _sentMarkers == markers) {
      return false;
    }
    final dark = widget.dark;
    await Future.wait([
      for (final p in markers.single.followedBy(markers.standOut))
        _addImage(map, p.icon, () => personIcon(p, dark: dark)),
      for (final c in markers.crowds) _addImage(map, c.icon, () => crowdIcon(c, dark: dark)),
    ]);
    await map.setGeoJsonSource('people', markerFeatures(markers).cast<String, dynamic>());
    _last.changed();
    _sentMarkers = markers;
    return true;
  }

  Future<void> _update() async {
    final map = _map;
    if (map == null || !_styleReady || !mounted || _covered) return;
    final scene = widget.view.scene;
    final dark = widget.dark;
    final sources = scene.sources(dark: dark);
    final sent = _sent;
    final news = {
      for (final MapEntry(key: id, value: key) in scene.keys.entries)
        if (!sent.containsKey(id) || sent[id] != key) id: key,
    };
    Future<void> send(String id, Object? data) async {
      await map.setGeoJsonSource(id, (data! as Map).cast<String, dynamic>());
      _last.changed();
      sent[id] = news[id];
    }

    // At once: every answer waits for a free moment, and there are few while a
    // map opens.
    Future<void> sendAll(Iterable<String> ids) => Future.wait([
      for (final id in ids)
        if (news.containsKey(id)) send(id, sources[id]!()),
    ]);

    final slow = {
      for (final id in news.keys)
        if (_slowSources.contains(id)) id: _worked(scene, id, dark: dark),
    };
    await sendAll(_iconless);
    await _addIcons(map, dark: dark);
    await sendAll({...news.keys}.difference(_iconless).difference(_slowSources));
    final people = await _sendMarkers();
    for (final MapEntry(key: id, value: data) in slow.entries) {
      final ready = await data;
      if (!mounted || !_styleReady || _covered || widget.dark != dark) return;
      // Another area or other colours by now: the next update brings them.
      if (widget.view.scene.keys[id] != news[id]) continue;
      await send(id, ready);
    }
    if (news.isNotEmpty || people) _drawOnceMore();
  }

  Future<void> _addIcons(MapLibreMapController map, {required bool dark}) async {
    final icons = await _icons(dark: dark);
    await Future.wait([
      for (final MapEntry(key: name, value: image) in icons.entries)
        _addImage(map, name, () => image),
    ]);
  }

  Future<void> _addImage(
    MapLibreMapController map,
    String name,
    FutureOr<Uint8List> Function() image,
  ) async {
    if (_images.add(name)) await map.addImage(name, await image(), false, mapIconScale);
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
    if (map == null || _covered) {
      _next = to;
    } else {
      unawaited(map.animateCamera(CameraUpdate.newCameraPosition(to)));
      // The camera only knows its new place once it has arrived.
      _arrival?.cancel();
      _arrival = Timer(const Duration(milliseconds: 350), () {});
    }
  }

  void _tellCamera() {
    final at = _map?.cameraPosition;
    if (at == null) return;
    widget.view.controller?.camera.value = _camera;
    if (((_arrangedFor ?? 0) - at.zoom).abs() > _sameZoom) _arrange();
  }

  void _created(MapLibreMapController map) {
    _map = map..addListener(_tellCamera);
    _tellCamera();
    if (_covered) map.pauseMap().ignore();
    _goToNext();
  }

  void _goToNext() {
    final map = _map;
    final to = _next;
    if (map == null || to == null) return;
    _next = null;
    unawaited(map.moveCamera(CameraUpdate.newCameraPosition(to)));
  }

  @override
  void fit(List<GeoPoint> points, EdgeInsets padding, double maxZoom) {
    if (points.isEmpty) return;
    _go(MapCamera.fit(points, widget.size, padding: padding, maxZoom: maxZoom));
  }

  @override
  void moveTo(GeoPoint point, double minZoom) {
    final zoom = math.max(_now?.zoom ?? 0, minZoom);
    // Centre in the part of the map that no panel covers.
    final camera = MapCamera.fit([point], widget.size, padding: widget.view.padding, maxZoom: zoom);
    _go(camera);
  }

  @override
  void keepInView(GeoPoint point, EdgeInsets padding) {
    final now = _now;
    if (now == null || _moving) return;
    final camera = MapCamera(GeoPoint(now.target.latitude, now.target.longitude), now.zoom);
    if (camera.shows(point, widget.size, padding: padding)) return;
    _go(MapCamera.fit([point], widget.size, padding: padding, maxZoom: now.zoom));
  }

  @override
  double? pixelsPerMetre(GeoPoint at) => _camera.pixelsPerMetre(at, widget.size);

  @override
  Future<GeoPoint?> myLocation() async {
    if (!widget.view.nativeLocation) return null;
    try {
      final at = await _map?.requestMyLocationLatLng();
      return at == null ? null : GeoPoint(at.latitude, at.longitude);
    } on PlatformException {
      return null; // The map is not ready yet, or already gone.
    }
  }

  /// Where a finger is, and how many metres it covers there.
  (MapCamera, double) _finger(LatLng at) {
    final here = MapCamera(GeoPoint(at.latitude, at.longitude), _camera.zoom);
    return (here, here.metersPerPixel * fingerPx);
  }

  void _longPress(math.Point<double> _, LatLng at) {
    final (here, reachM) = _finger(at);
    widget.view.onLongPress!(here.center, reachM);
  }

  void _tap(math.Point<double> _, LatLng at) {
    final (here, reachM) = _finger(at);
    final near = MapCamera(here.center, math.max(here.zoom, partingZoom));
    final hit =
        _markers.hitAt(
          widget.size.center(Offset.zero),
          _projection(here),
          near: _projection(near),
        ) ??
        hitTest(widget.view.scene, here.center, reachM, zoom: here.zoom);
    widget.view.onTap?.call(hit);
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
      onMapClick: view.onTap == null ? null : _tap,
      onMapLongClick: view.onLongPress == null ? null : _longPress,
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

final _iconsOf = <bool, Future<Map<String, Uint8List>>>{};

/// The icons of the map style, made once for all maps.
Future<Map<String, Uint8List>> _icons({required bool dark}) => _iconsOf[dark] ??= () async {
  final icons = {
    arrowImage: arrowIcon(),
    meetImage: meetIcon(),
    ownPlaceImage: ownPlaceSign(dark: dark),
    for (final kind in PlaceKind.values) placeImage(kind): placeSign(kind, dark: dark),
  };
  for (final d in Difficulty.values) {
    final color = difficultyColor(d, dark: dark);
    final casing = difficultyCasing(d, dark: dark);
    final id = hex(color);
    if (icons.containsKey(pisteHeadImage(id))) continue;
    icons[pisteHeadImage(id)] = headIcon(color, casing);
    for (var n = 1; n <= pisteSignWidths; n++) {
      icons[pisteSignImage(id, n)] = signIcon(color, casing, n);
    }
  }
  return {for (final MapEntry(:key, :value) in icons.entries) key: await value};
}();

/// Sent before the icons are there: the own track first, then what is quick.
const _iconless = {'track', 'me', 'highlight', 'lifts', 'stations', 'junctions', 'spot'};

/// They take a second or more for a large map, too long to hold up the screen.
const _slowSources = {'pistes', 'steepness', 'piste-names'};

/// Kept for the next page with a map on it.
final _made = Expando<Map<Object, Future<Object?>>>();

Future<Object?> _worked(MapScene scene, String id, {required bool dark}) {
  final MapScene(:skiMap, :coloring, :steepness, :hardest) = scene;
  final made = _made[skiMap] ??= {};
  final key = (id, scene.keys[id], dark);
  Future<Object?> work() async {
    try {
      return await compute(_work, (
        scene: MapScene(skiMap: skiMap, coloring: coloring, steepness: steepness, hardest: hardest),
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
