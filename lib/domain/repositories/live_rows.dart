import 'dart:async';

/// The current rows of a live Drift query, without cancelling it afterwards.
///
/// While something else keeps [rows] open, Drift answers from memory. It drops
/// the rows it holds (and any read in flight) before a write to their table
/// completes, so a read made right after awaiting a write always sees it,
/// whoever wrote. Listening to `tableUpdates` to clear a cache would not
/// guarantee that: its events arrive after the write returns.
Future<List<T>> currentRows<T>(Stream<List<T>> rows) {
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
