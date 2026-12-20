/// Tracks asynchronous request generations so stale results can be ignored.
class AsyncRequestGuard {
  int _generation = 0;

  /// Starts a request and returns the generation it belongs to.
  int begin() => ++_generation;

  /// Invalidates every request started before this call.
  void invalidate() {
    _generation++;
  }

  /// Whether [token] still belongs to the latest request generation.
  bool isCurrent(int token) => token == _generation;
}
