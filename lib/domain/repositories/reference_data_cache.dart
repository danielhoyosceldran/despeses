import 'dart:async';

import '../../data/database.dart';
import 'category_repository.dart';
import 'event_project_repository.dart';
import 'payment_method_repository.dart';
import 'tag_repository.dart';

/// In-memory cache of rarely-changing "configuration" data (categories, tags,
/// tag groups, payment methods, events, projects), so opening a picker doesn't
/// query the database again.
///
/// It keeps itself up to date: each list is a live query, kept open from its
/// first read until [dispose]. Drift drops the rows it holds (and any read in
/// flight) before a write to their table completes, so a read made right after
/// awaiting a write always sees it, whoever wrote. Listening to `tableUpdates`
/// instead would not guarantee that: its events arrive after the write returns.
class ReferenceDataCache {
  ReferenceDataCache({
    required this._categories,
    required this._tags,
    required this._tagGroups,
    required this._paymentMethods,
    required this._events,
    required this._projects,
  });

  final CategoryRepository _categories;
  final TagRepository _tags;
  final TagGroupRepository _tagGroups;
  final PaymentMethodRepository _paymentMethods;
  final EventRepository _events;
  final ProjectRepository _projects;

  final Map<Type, StreamSubscription<void>> _open = {};

  Future<List<Category>> categories() => _latest(_categories.watchAll());

  Future<List<Tag>> tags() => _latest(_tags.watchAll());

  Future<List<TagGroup>> tagGroups() => _latest(_tagGroups.watchAll());

  Future<List<PaymentMethod>> paymentMethods() => _latest(_paymentMethods.watchAll());

  Future<List<Event>> events() => _latest(_events.watchAll());

  Future<List<Project>> projects() => _latest(_projects.watchAll());

  Future<List<T>> _latest<T>(Stream<List<T>> rows) {
    // Drift shares the rows between listeners of the same query for as long as
    // one remains. Whoever awaits the read gets its errors, not this listener.
    _open[T] ??= rows.listen((_) {}, onError: (_) {});
    // Not `rows.first`: it also waits for its subscription to be cancelled,
    // which never happens under the fake clock of the widget tests.
    final result = Completer<List<T>>();
    late final StreamSubscription<List<T>> reader;
    reader = rows.listen(
      (list) {
        reader.cancel();
        result.complete(list);
      },
      onError: result.completeError,
      onDone: () => result.completeError(StateError('The database was closed during the read.')),
      cancelOnError: true,
    );
    return result.future;
  }

  void dispose() {
    for (final subscription in _open.values) {
      subscription.cancel();
    }
    _open.clear();
  }
}
