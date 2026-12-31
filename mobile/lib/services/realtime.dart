import 'dart:async';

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
    // Dibuka saat offline: token menyusul begitu tersambung.
    if (_api.accessToken == null) {
      _retry();
      return;
    }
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

  Timer? _next;
  void _retry() {
    if (_closed || (_next?.isActive ?? false)) return;
    _socket?.dispose();
    _next = Timer(const Duration(seconds: 5), () async {
      try {
        await _api.refresh();
      } catch (_) {
        // Dicoba lagi pada putaran berikutnya.
      }
      if (!_closed) start();
    });
  }

  void stop() {
    _closed = true;
    _next?.cancel();
    _socket?.dispose();
  }
}
