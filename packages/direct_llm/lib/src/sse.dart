/// Server-sent events, as OpenAI-compatible endpoints emit them.
///
/// Kept separate from HTTP so it can be tested against the awkward cases an
/// endpoint actually produces: `data:` lines split mid-JSON, blank-line
/// keep-alives, comment lines, and a stream that ends without `[DONE]`.
library;

/// One dispatched SSE event.
final class SseEvent {
  const SseEvent({this.event, required this.data});

  /// The `event:` field, when the endpoint sends one.
  final String? event;

  /// The joined `data:` payload, without the field prefix.
  final String data;
}

/// Incremental parser: feed it decoded text, take whatever events complete.
///
/// Line-oriented because that is how the format is defined; a chunk boundary can
/// land anywhere, including inside a JSON payload, so buffering is mandatory.
/// The pending text is a plain String sliced once per call rather than a
/// StringBuffer re-serialised per line, so a long answer costs O(n).
final class SseParser {
  String _pending = '';

  /// Field values accumulate until a blank line dispatches the event.
  String? _event;
  final List<String> _data = <String>[];

  /// Feed a decoded chunk and return the events it completed.
  List<SseEvent> add(String chunk) {
    _pending += chunk;
    final events = <SseEvent>[];

    var start = 0;
    while (true) {
      final newline = _pending.indexOf('\n', start);
      if (newline < 0) break;
      var line = _pending.substring(start, newline);
      start = newline + 1;
      // The format allows CRLF; the CR is not part of the value.
      if (line.endsWith('\r')) line = line.substring(0, line.length - 1);

      final dispatched = _handleLine(line);
      if (dispatched != null) events.add(dispatched);
    }
    _pending = start == 0 ? _pending : _pending.substring(start);
    return events;
  }

  SseEvent? _handleLine(String line) {
    if (line.isEmpty) return _dispatch();

    // A line starting with ':' is a comment (keep-alive); ignore it.
    if (line.startsWith(':')) return null;

    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    var value = colon < 0 ? '' : line.substring(colon + 1);
    // A single space after the colon is part of the framing, not the value.
    if (value.startsWith(' ')) value = value.substring(1);

    switch (field) {
      case 'event':
        _event = value;
      case 'data':
        _data.add(value);
      default:
        // id/retry and unknown fields carry nothing this client needs.
        break;
    }
    return null;
  }

  SseEvent? _dispatch() {
    if (_data.isEmpty) {
      // A blank line with no data is a keep-alive, not an event.
      _event = null;
      return null;
    }
    final event = SseEvent(event: _event, data: _data.join('\n'));
    _event = null;
    _data.clear();
    return event;
  }

  /// Flush a final event when the stream ends without a trailing blank line.
  ///
  /// Endpoints do truncate; dropping the last event would silently lose the tail
  /// of an answer.
  SseEvent? flush() {
    // A partial trailing line is still a complete field line as far as SSE is
    // concerned: the stream just did not end with a newline.
    if (_pending.isNotEmpty) {
      final line = _pending.endsWith('\r')
          ? _pending.substring(0, _pending.length - 1)
          : _pending;
      _pending = '';
      final dispatched = _handleLine(line);
      if (dispatched != null) return dispatched;
    }
    return _dispatch();
  }
}
