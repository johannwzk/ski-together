import 'package:flutter/foundation.dart';

import '../app_api.dart';
import 'database.dart';
import 'json_codec.dart';

const _key = 'routes';

class DbRouteStore implements RouteStore {
  DbRouteStore(this._db)
    : _book = ValueNotifier(switch (_db.getJson(_key)) {
        final Json j => RouteBook.fromJson(j),
        _ => const RouteBook(),
      });

  final AppDb _db;
  final ValueNotifier<RouteBook> _book;

  @override
  ValueListenable<RouteBook> get book => _book;

  @override
  Future<void> update(RouteBook book) async {
    _db.putJson(_key, KeptApart.anonymousRoutes(book.toJson()));
    _book.value = book;
  }
}
