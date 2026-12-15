class CodePointRanges {
  const CodePointRanges(this._endpoints);

  final List<int> _endpoints;

  bool contains(int codePoint) {
    var low = 0;
    var high = _endpoints.length ~/ 2;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (codePoint < _endpoints[2 * middle]) {
        high = middle;
      } else if (codePoint > _endpoints[2 * middle + 1]) {
        low = middle + 1;
      } else {
        return true;
      }
    }
    return false;
  }
}
