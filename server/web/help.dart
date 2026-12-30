import 'package:ski_core/ski_core.dart';
import 'package:web/web.dart' as web;

import 'dom.dart';
import 'status.dart';

/// Over everything else while somebody calls for help: who, where, who is on the way, and
/// the number of the rescue service.
class HelpCard {
  HelpCard({required this.onPerson, required this.onMyWay}) {
    root = el(
      'section',
      className: 'help',
      children: [
        _spoken,
        _count,
        _callers,
        el('div', className: 'calls', children: [_numbers, _go]),
        _said,
        _error,
      ],
    );
    show(root, false);
    show(_error, false);
  }

  final void Function(String memberId) onPerson;

  /// Tells the group; returns what to say when that did not work.
  final Future<String?> Function() onMyWay;

  late final web.HTMLElement root;
  final _spoken = el('p', className: 'spoken')..setAttribute('role', 'alert');
  final _count = el('h2');
  final _callers = el('div', className: 'callers');
  final _far = el('p', className: 'far', text: t.nameTheCountry);
  final _numbers = el('div', className: 'numbers');
  late final _go = el(
    'button',
    className: 'main',
    text: t.message(MessageKind.onMyWay),
    onClick: _tapped,
  );
  final _said = el('p', text: t.youAreOnYourWay);
  final _error = el('p')..setAttribute('role', 'alert');
  final _rows = <String, _Caller>{};
  var _shownNumbers = '';
  bool _busy = false;

  bool get visible => _rows.isNotEmpty;

  /// [callers] are those with a [Member.help], [own] is where this phone is, if known.
  void update(
    GroupState group,
    String ownId,
    LivePosition? own,
    List<FriendView> callers,
    DateTime now,
  ) {
    _rows.removeWhere((id, row) {
      final over = callers.every((f) => f.member.help!.id != id);
      if (over) row.root.remove();
      return over;
    });
    show(root, callers.isNotEmpty);
    if (callers.isEmpty) return show(_error, false);

    for (final f in callers) {
      final id = f.member.id;
      final row = _rows[f.member.help!.id] ??= _Caller(() => onPerson(id));
      if (row.root.parentElement == null) _callers.append(row.root);
      row.update(f, comingTo(f.member, group.members.where((m) => m.id != ownId), now));
    }
    // The second one may be out of sight on a small screen.
    show(_count, callers.length > 1);
    root.classList.toggle('several', callers.length > 1);
    if (callers.length > 1) setText(_count, t.peopleNeedHelp(callers.length));
    if (_callers.lastElementChild != _far) _callers.append(_far);
    show(_far, mayBeFar(own, callers.map((f) => f.member), now));
    setText(_spoken, callers.map((f) => t.needsHelp(f.member.name)).join(' '));

    final numbers = numbersFor(own, now);
    final wanted = numbers.map((n) => n.number).join(' ');
    if (wanted != _shownNumbers) {
      _shownNumbers = wanted;
      _numbers.textContent = '';
      for (final n in numbers) {
        _numbers.append(
          el('a', className: 'main', text: t.call(n.number))
            ..setAttribute('href', 'tel:${n.number}')
            ..setAttribute('aria-label', '${t.call(n.number)}, ${t.emergencyNumber(n)}'),
        );
      }
    }

    final me = group.members.where((m) => m.id == ownId);
    final said = callers.every((f) => comingTo(f.member, me, now).isNotEmpty);
    show(_go, !said);
    show(_said, said);
    if (said) show(_error, false);
  }

  Future<void> _tapped() async {
    if (_busy) return;
    _busy = true;
    _go.toggleAttribute('disabled', true);
    String? trouble;
    try {
      trouble = await onMyWay();
    } catch (e) {
      logError(e);
      trouble = t.didNotWork;
    } finally {
      _busy = false;
      _go.toggleAttribute('disabled', false);
    }
    setText(_error, trouble ?? '');
    show(_error, trouble != null);
  }
}

class _Caller {
  _Caller(void Function() onClick) {
    root = el(
      'button',
      children: [
        icon(sosIcon),
        el('span', className: 'text', children: [_name, _since, _where, _coming]),
      ],
      onClick: onClick,
    );
  }

  late final web.HTMLElement root;
  final _name = el('b'), _since = el('span'), _where = el('small'), _coming = el('span');

  void update(FriendView f, List<Member> coming) {
    setText(_name, f.member.name);
    setText(_since, f.status);
    setText(_where, f.note ?? '');
    setText(_coming, coming.map((m) => t.isOnTheWay(m.name)).join(', '));
    show(_coming, coming.isNotEmpty);
  }
}
