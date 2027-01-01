import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import 'map_repository.dart';

/// The numbers that came with the app, until newer ones have been fetched. So there are some
/// from the first moment on, also without reception.
class KeptPatrols implements PatrolController {
  KeptPatrols({required AppDb db, required this.maps, this.bundled = _asset})
    : _db = db,
      own = ValueNotifier(_read(db));

  final AppDb _db;
  final MapRepository maps;
  final Future<String> Function() bundled;

  static const _key = 'patrol';
  static Future<String> _asset() => rootBundle.loadString('assets/patrol.json', cache: false);

  @override
  final ValueNotifier<SkiPatrolList> known = ValueNotifier(const SkiPatrolList());

  @override
  final ValueNotifier<List<SkiPatrol>> own;

  @override
  Future<void> refresh() async {
    if (known.value.patrols.isEmpty) {
      _take(SkiPatrolList.fromJson(jsonDecode(await bundled())));
      _take(await maps.patrols(refresh: false));
    }
    _take(await maps.patrols(refresh: true));
  }

  void _take(SkiPatrolList? list) {
    if (list != null && list.version > known.value.version) known.value = list;
  }

  @override
  void save(SkiPatrol patrol) => _keep([
    patrol,
    for (final p in own.value)
      if (p.id != patrol.id) p,
  ]);

  @override
  void remove(String id) => _keep([
    for (final p in own.value)
      if (p.id != id) p,
  ]);

  void _keep(List<SkiPatrol> patrols) {
    _db.putJson(_key, [for (final p in patrols) p.toJson()]);
    own.value = patrols;
  }

  static List<SkiPatrol> _read(AppDb db) {
    final stored = db.getJson(_key);
    return [
      if (stored is List)
        for (final entry in stored)
          if (entry is Map) ?_patrol(entry.cast()),
    ];
  }

  static SkiPatrol? _patrol(Map<String, Object?> json) {
    try {
      return SkiPatrol.fromJson(json);
    } on FormatException {
      return null;
    }
  }
}
