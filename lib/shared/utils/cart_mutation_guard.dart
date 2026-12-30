/// Prevents overlapping cart mutations and ignores completions from old sessions.
class CartMutationGuard {
  int _generation = 0;
  final Map<String, int> _active = <String, int>{};

  /// Whether any cart mutation is currently in progress.
  bool get hasActiveMutations => _active.isNotEmpty;

  /// Starts a mutation for [itemId], or returns null if one is already active.
  int? begin(String itemId) {
    if (_active.containsKey(itemId)) return null;
    final token = ++_generation;
    _active[itemId] = token;
    return token;
  }

  bool isActive(String itemId) => _active.containsKey(itemId);

  /// Releases only the mutation represented by [token].
  void finish(String itemId, int token) {
    if (_active[itemId] == token) _active.remove(itemId);
  }

  /// Invalidates every outstanding mutation when the account changes.
  void invalidate() {
    _generation++;
    _active.clear();
  }
}
