import 'package:socket_io_client/socket_io_client.dart' as io;

import 'api.dart';

/// Sambungan real-time. Setiap kali terputus, token diperbarui sebelum menyambung lagi.
class Realtime {
  Realtime(this._api, this._onEvent);
  final Api _api;
  final void Function(String event, dynamic data) _onEvent;
  io.Socket? _socket;
  bool _closed = false;

  void start() {
    if (_api.accessToken == null) return;
    final s = io.io(
      _api.server,
      io.OptionBuilder().setTransports(['websocket']).disableAutoConnect().disableReconnection().enableForceNew().setAuth({'token': _api.accessToken}).build(),
    );
    _socket = s;
    for (final e in ['attendance', 'notification']) {
      s.on(e, (d) => _onEvent(e, d));
    }
    s.onDisconnect((_) => _retry());
    s.onConnectError((_) => _retry());
    s.connect();
  }

  bool _waiting = false;
  Future<void> _retry() async {
    if (_closed || _waiting) return;
    _waiting = true;
    _socket?.dispose();
    await Future<void>.delayed(const Duration(seconds: 5));
    try {
      if (!_closed) await _api.refresh();
    } catch (_) {
      // Dicoba lagi pada putaran berikutnya.
    }
    _waiting = false;
    if (!_closed) start();
  }

  void stop() {
    _closed = true;
    _socket?.dispose();
  }
}
