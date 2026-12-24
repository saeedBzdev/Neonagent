/// Cancellation shared by the agent loop, HTTP streams and tools.
library;


/// A cancellation flag shared by the agent loop, the HTTP stream and tools.
class CancelToken {
  bool _cancelled = false;
  final _listeners = <void Function()>[];
  bool get isCancelled => _cancelled;
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  /// Registers [l]; the returned function unregisters it (call it in a
  /// `finally` so long runs with many requests do not pile up listeners).
  void Function() onCancel(void Function() l) {
    _listeners.add(l);
    return () => _listeners.remove(l);
  }
}

class CancelledException implements Exception {
  @override
  String toString() => 'cancelled';
}
