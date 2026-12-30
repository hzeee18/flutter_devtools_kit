import 'dart:collection';

/// A fixed-capacity FIFO buffer: adding beyond [capacity] drops the oldest item.
///
/// Backed by one preallocated circular array: [add] is O(1) and never grows
/// or shifts anything. Read it without copying through [view]; [toList] makes
/// a snapshot for callers that need one.
class RingBuffer<T> {
  RingBuffer(int capacity)
    : assert(capacity > 0, 'capacity must be positive'),
      _slots = List<T?>.filled(capacity, null);

  List<T?> _slots;
  int _head = 0; // index of the oldest item
  int _length = 0;

  int get capacity => _slots.length;
  int get length => _length;
  bool get isEmpty => _length == 0;

  /// Changes the capacity, dropping the oldest items if needed.
  set capacity(int value) {
    assert(value > 0, 'capacity must be positive');
    if (value == _slots.length) return;
    final keep = _length < value ? _length : value;
    final next = List<T?>.filled(value, null);
    for (var i = 0; i < keep; i++) {
      next[i] = _slots[(_head + (_length - keep) + i) % _slots.length];
    }
    _slots = next;
    _head = 0;
    _length = keep;
  }

  /// Adds [item]. Returns the evicted item, if any.
  T? add(T item) {
    final cap = _slots.length;
    if (_length < cap) {
      _slots[(_head + _length) % cap] = item;
      _length++;
      return null;
    }
    final evicted = _slots[_head];
    _slots[_head] = item;
    _head = (_head + 1) % cap;
    return evicted;
  }

  /// Item [i], oldest first (`0` .. `length - 1`).
  T operator [](int i) {
    RangeError.checkValidIndex(i, this, 'index', _length);
    return _slots[(_head + i) % _slots.length] as T;
  }

  void clear() {
    _slots.fillRange(0, _slots.length, null);
    _head = 0;
    _length = 0;
  }

  /// Live, read-only, index-based view (oldest first). No copy: it reflects
  /// later changes, so do not hold on to it across awaits expecting a snapshot.
  List<T> get view => _RingView<T>(this);

  /// Snapshot, oldest first.
  List<T> toList() => List<T>.unmodifiable(view);

  void removeWhere(bool Function(T item) test) {
    final kept = <T>[
      for (var i = 0; i < _length; i++)
        if (!test(this[i])) this[i],
    ];
    clear();
    kept.forEach(add);
  }
}

class _RingView<T> extends ListBase<T> {
  _RingView(this._ring);

  final RingBuffer<T> _ring;

  @override
  int get length => _ring.length;

  @override
  set length(int _) => throw UnsupportedError('read-only view');

  @override
  T operator [](int index) => _ring[index];

  @override
  void operator []=(int index, T value) => throw UnsupportedError('read-only view');
}
