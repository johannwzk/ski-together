import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../map/crowds.dart';
import '../map/hand_moves.dart';
import '../map/map_hit.dart';
import '../map/map_people.dart';
import '../map/ski_map_view.dart';
import '../theme/colors.dart';
import 'picture_camera.dart';
import 'picture_painter.dart';
import 'picture_scene.dart';
import 'picture_tiles.dart';

/// A resort's piste map with everything on it that has a certain place there. Lies on top of
/// a [SkiMapView] and answers to the same controller.
class PisteMapSurface extends StatefulWidget {
  const PisteMapSurface({
    super.key,
    required this.picture,
    required this.scene,
    required this.people,
    required this.placer,
    required this.controller,
    required this.padding,
    required this.meIsOld,
    this.onTap,
    this.onLongPress,
    this.onPanned,
  });

  final PisteMapPicture picture;
  final PictureScene scene;
  final ValueListenable<MapPeople> people;

  /// Null for a picture without places.
  final PanoramaPlacer? placer;
  final SkiMapController controller;

  /// What is covered by the panel and the numbers.
  final EdgeInsets padding;
  final bool meIsOld;
  final void Function(MapHit? hit)? onTap;

  /// Null when nobody can say which place that is.
  final void Function(GeoPoint? at, double reachM)? onLongPress;
  final VoidCallback? onPanned;

  @override
  State<PisteMapSurface> createState() => PisteMapSurfaceState();
}

class PisteMapSurfaceState extends State<PisteMapSurface>
    with SingleTickerProviderStateMixin
    implements MapMover {
  /// Widths of the screen the picture is wide: around one place, and at most for several.
  static const _near = 3.5, _nearest = 5.0;

  /// How much of the mountains a picture shows from left to right, more or less.
  static const _areaM = 6000.0;

  /// Room for the buttons at the right edge.
  static const _buttons = 70.0;

  late PictureTiles _tiles = PictureTiles(widget.picture);
  final _camera = ValueNotifier<PictureCamera?>(null);
  late final _flight = AnimationController(vsync: this)..addListener(_fly);
  PictureCamera Function(double t)? _way;
  Size _size = Size.zero;
  double _pixelRatio = 1;

  /// Nobody has moved the picture yet: it goes to my position once that is known.
  bool _untouched = true;
  bool _held = false;
  double _scale = 1;

  final _crowds = CrowdKeeper();
  final _markers = ValueNotifier(const Markers());

  /// Where people are on the picture, which takes a moment to find out.
  var _places = <GeoPoint, PicturePlace?>{};

  @visibleForTesting
  Markers get markers => _markers.value;

  /// Where on the screen a place of the picture is.
  Offset whereIs(PicturePoint p) => _camera.value!.project(p, _size);

  @override
  void initState() {
    super.initState();
    widget.controller.attach(this);
    widget.people.addListener(_arrange);
  }

  @override
  void didUpdateWidget(PisteMapSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (old.controller != widget.controller) {
      old.controller.detach(this);
      widget.controller.attach(this);
    }
    if (old.people != widget.people) {
      old.people.removeListener(_arrange);
      widget.people.addListener(_arrange);
    }
    if (old.people != widget.people || old.placer != widget.placer) {
      _places = {};
      _arrange();
    }
    if (old.picture != widget.picture) {
      // The same tiles, only with other places on them, are loaded again as well.
      final before = _tiles;
      _tiles = PictureTiles(widget.picture);
      WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
      if (_camera.value case final camera?) _show(camera);
    }
    if (widget.scene.me case final me? when _untouched && old.scene.me == null) {
      _untouched = false;
      _goTo(me.at);
    }
  }

  @override
  void dispose() {
    widget.controller.detach(this);
    widget.people.removeListener(_arrange);
    _markers.dispose();
    _flight.dispose();
    _tiles.dispose();
    _camera.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ people

  PicturePlace? _placeOf(GeoPoint at) => _places.putIfAbsent(at, () => widget.placer?.place(at));

  Projection _projection(PictureCamera camera) => (at) {
    final place = _placeOf(at);
    return place == null ? null : camera.project(place.at, _size);
  };

  void _arrange() {
    final camera = _camera.value;
    if (camera == null) return;
    final all = widget.people.value;
    final here = {
      for (final p in all.people) ...[p.at, ?p.before, ...p.trail],
      ?all.me,
    };
    _places.removeWhere((at, _) => !here.contains(at));
    _markers.value = _crowds.arrange(all, _projection(camera));
  }

  // ------------------------------------------------------------------ camera

  Rect get _whole => Rect.fromLTWH(0, 0, 1, widget.picture.ratio);

  void _show(PictureCamera camera) {
    final shown = _inside(camera);
    final sameSize = shown.widthPx == _camera.value?.widthPx;
    _camera.value = shown;
    if (!sameSize) _arrange();
    _tiles.want(shown, _size, _pixelRatio);
  }

  /// Every place can be brought into the free part of the screen, but no further.
  PictureCamera _inside(PictureCamera camera) {
    final ratio = widget.picture.ratio;
    final least = math.min(_size.width, _size.height / ratio);
    final most = math.max(least, widget.picture.width * 2 / _pixelRatio);
    final widthPx = camera.widthPx.clamp(least, most);
    double centre(double at, double length, double screen, double before, double after) {
      final a = before, b = screen - after - length * widthPx;
      final start = (screen / 2 - at * widthPx).clamp(math.min(a, b), math.max(a, b));
      return (screen / 2 - start) / widthPx;
    }

    final buttons = math.min(_buttons, math.max(0.0, widthPx - _size.width));
    return PictureCamera(
      PicturePoint(
        widthPx <= _size.width ? 0.5 : centre(camera.center.x, 1, _size.width, 0, buttons),
        centre(
          camera.center.y,
          ratio,
          _size.height,
          widget.padding.top - 40,
          widget.padding.bottom - 40,
        ),
      ),
      widthPx,
    );
  }

  void _fly() {
    if (_way case final way?) _show(way(_flight.value));
  }

  void _go(PictureCamera to, {int milliseconds = 350, Curve curve = Curves.easeInOut}) {
    final from = _camera.value;
    if (from == null) return;
    final end = _inside(to);
    if (from == end) return;
    _way = (t) => t == 1 ? end : PictureCamera.between(from, end, curve.transform(t));
    _flight
      ..duration = Duration(milliseconds: milliseconds)
      ..forward(from: 0);
  }

  void _goTo(PicturePoint at) {
    final now = _camera.value;
    if (now != null) _go(_around(at, math.max(now.widthPx, _size.width * _near)));
  }

  PictureCamera _around(PicturePoint at, double widthPx) => PictureCamera.fit(
    Rect.fromLTWH(at.x, at.y, 0, 0),
    _size,
    padding: widget.padding,
    maxWidthPx: widthPx,
  );

  PictureCamera _first() {
    final me = widget.scene.me;
    if (me == null) {
      return PictureCamera.fit(_whole, _size, padding: EdgeInsets.only(top: widget.padding.top));
    }
    _untouched = false;
    return _around(me.at, _size.width * _near);
  }

  @override
  void fit(List<GeoPoint> points, EdgeInsets padding, double maxZoom) {
    Rect? box;
    for (final p in points) {
      final at = widget.placer?.place(p)?.at;
      if (at == null) continue;
      final here = Rect.fromLTWH(at.x, at.y, 0, 0);
      box = box == null ? here : box.expandToInclude(here);
    }
    _go(
      box == null
          ? PictureCamera.fit(_whole, _size, padding: padding)
          : PictureCamera.fit(box, _size, padding: padding, maxWidthPx: _size.width * _nearest),
    );
  }

  @override
  void moveTo(GeoPoint point, double minZoom) {
    if (widget.placer?.place(point) case final place?) _goTo(place.at);
  }

  @override
  void keepInView(GeoPoint point, EdgeInsets padding) {
    final now = _camera.value;
    if (now == null || _held || _flight.isAnimating) return;
    final at = widget.placer?.place(point)?.at;
    if (at == null || now.shows(at, _size, padding: padding)) return;
    _go(_around(at, now.widthPx));
  }

  @override
  double? pixelsPerMetre(GeoPoint at) {
    final camera = _camera.value, place = _placeOf(at);
    if (camera == null || place == null) return null;
    final isSeen = (Offset.zero & _size).inflate(30).contains(camera.project(place.at, _size));
    return isSeen ? camera.widthPx / _areaM : null;
  }

  @override
  Future<GeoPoint?> myLocation() async => null;

  // ----------------------------------------------------------------- fingers

  void _start(ScaleStartDetails details) {
    _flight.stop();
    _held = true;
    _untouched = false;
    _scale = 1;
  }

  void _update(ScaleUpdateDetails details) {
    final now = _camera.value;
    if (now == null) return;
    final moved = now.movedBy(details.focalPointDelta);
    final factor = details.scale / _scale;
    _scale = details.scale;
    // First the size that is allowed: at its end the picture must not slide away.
    final widthPx = _inside(PictureCamera(moved.center, now.widthPx * factor)).widthPx;
    _show(moved.resized(widthPx, details.localFocalPoint, _size));
  }

  void _end(ScaleEndDetails details) {
    _held = false;
    final now = _camera.value;
    final speed = details.velocity.pixelsPerSecond;
    if (now == null || details.pointerCount > 0 || speed.distance < 150) return;
    _go(now.movedBy(speed * 0.12), milliseconds: 600, curve: Curves.easeOutQuart);
  }

  void _zoomIn(TapDownDetails details) {
    final now = _camera.value;
    if (now == null) return;
    _untouched = false;
    final widthPx = _inside(PictureCamera(now.center, now.widthPx * 2)).widthPx;
    _go(now.resized(widthPx, details.localPosition, _size), milliseconds: 250);
  }

  void _tap(TapUpDetails details) => widget.onTap?.call(hitAt(details.localPosition));

  /// What a tap there means, in the same order as on the normal map.
  MapHit? hitAt(Offset at) {
    final camera = _camera.value;
    if (camera == null) return null;
    final near = PictureCamera(camera.center, math.max(camera.widthPx, _size.width * _nearest));
    final person = _markers.value.hitAt(at, _projection(camera), near: _projection(near));
    if (person != null) return person;
    if (widget.scene.meet case final meet?) {
      final pin = camera.project(meet.at, _size) - const Offset(0, 22);
      if ((pin - at).distance < fingerPx * 1.3) return const MapHit(meet: true);
    }
    T? nearest<T>(Iterable<(T, PicturePoint)> all, double reachPx) {
      T? found;
      for (final (what, place) in all) {
        final d = (camera.project(place, _size) - at).distance;
        if (d < reachPx) (found, reachPx) = (what, d);
      }
      return found;
    }

    final own = nearest(widget.scene.ownPlaces.map((p) => (p.$1, p.$2.at)), fingerPx);
    if (own != null) return MapHit(own: own);
    final hut = nearest(shownHuts(widget.scene, camera), fingerPx * 0.8);
    if (hut != null) return MapHit(place: hut);
    if (showsJunctions(camera)) {
      final junction = nearest(widget.scene.junctions, fingerPx * 0.8);
      if (junction != null) return MapHit(junction: junction);
    }
    return _lineAt(camera.unproject(at, _size), fingerPx / camera.widthPx);
  }

  /// Far out a finger would cover half of the slopes, so it reaches less far there.
  List<PictureTouch> _touched(PicturePoint at, double reach) => [
    ...?widget.placer?.touch(at, withinWidths: math.min(reach, 0.02)).where(_isShown),
  ];

  /// Ski routes can be taken off the map.
  bool _isShown(PictureTouch touch) {
    final map = widget.scene.scene.skiMap;
    return map.liftById.containsKey(touch.id) || map.pisteById.containsKey(touch.id);
  }

  MapHit? _lineAt(PicturePoint at, double reach) {
    final map = widget.scene.scene.skiMap;
    final touched = _touched(at, reach);
    if (touched.isEmpty) return null;
    final lift = touched.where((t) => map.liftById.containsKey(t.id)).firstOrNull;
    if (lift != null && lift.distanceWidths <= touched.first.distanceWidths + reach * 0.25) {
      return MapHit(lift: map.liftById[lift.id], at: lift.geo);
    }
    return MapHit(piste: map.pisteById[touched.first.id], at: touched.first.geo);
  }

  void _longPress(LongPressStartDetails details) {
    final camera = _camera.value;
    if (camera == null) return;
    final at = camera.unproject(details.localPosition, _size);
    final touched = _touched(at, fingerPx / camera.widthPx).firstOrNull;
    // It is exactly on a lift or piste, and the route on the same one is only a little beside.
    widget.onLongPress?.call(touched?.geo, PanoramaPlacer.onLineM / 2);
  }

  @override
  Widget build(BuildContext context) {
    final settings = MediaQuery.gestureSettingsOf(context);
    // The pages around the map also wait for a drag, and it takes a scale gesture twice as far
    // to begin.
    final eager = DeviceGestureSettings(touchSlop: (settings.touchSlop ?? kTouchSlop) * 0.45);
    return HandMoves(
      onMove: widget.onPanned,
      child: LayoutBuilder(
        builder: (context, box) {
          final pixelRatio = MediaQuery.devicePixelRatioOf(context);
          if (box.biggest != _size || pixelRatio != _pixelRatio) {
            _size = box.biggest;
            _pixelRatio = pixelRatio;
            _flight.stop();
            _show(_camera.value ?? _first());
          }
          return RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: {
              TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                TapGestureRecognizer.new,
                (r) => r
                  ..onTapUp = _tap
                  ..gestureSettings = settings,
              ),
              DoubleTapGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
                    DoubleTapGestureRecognizer.new,
                    (r) => r
                      ..onDoubleTapDown = _zoomIn
                      ..onDoubleTap = () {}
                      ..gestureSettings = settings,
                  ),
              LongPressGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                    LongPressGestureRecognizer.new,
                    (r) => r
                      ..onLongPressStart = _longPress
                      ..gestureSettings = settings,
                  ),
              _PinchRecognizer: GestureRecognizerFactoryWithHandlers<_PinchRecognizer>(
                _PinchRecognizer.new,
                (r) => r
                  ..onStart = _start
                  ..onUpdate = _update
                  ..onEnd = _end
                  ..gestureSettings = eager,
              ),
            },
            child: ColoredBox(
              color: context.colors.page,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(painter: TilePainter(_tiles, _camera, _pixelRatio)),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: PicturePainter(
                        scene: widget.scene,
                        camera: _camera,
                        dark: context.isDark,
                        colors: context.colors,
                      ),
                    ),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: PicturePeoplePainter(
                        markers: _markers,
                        placeOf: _placeOf,
                        me: widget.scene.me,
                        meColor: memberColor(widget.scene.scene.meColor),
                        meIsOld: widget.meIsOld,
                        camera: _camera,
                        dark: context.isDark,
                        colors: context.colors,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// With a second finger down it is about the picture, before the pages around it take the first
/// one that moves sideways.
class _PinchRecognizer extends ScaleGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    if (pointerCount > 1) resolve(GestureDisposition.accepted);
  }
}
