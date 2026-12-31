import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/api.dart';
import '../services/realtime.dart';

typedef Json = Map<String, dynamic>;
Json asJson(dynamic v) => Map<String, dynamic>.from(v as Map);
List<Json> asList(dynamic v) => [for (final x in v as List) asJson(x)];

class Session {
  const Session(this.data);
  final Json data;
  String get role => data['role'] as String;
  String get username => data['username'] as String;
  bool get mustChangePassword => data['mustChangePassword'] == true;
  bool get mfaEnabled => data['mfaEnabled'] == true;
  Json? get employee => data['employee'] == null ? null : asJson(data['employee']);
  Json? get school => data['school'] == null ? null : asJson(data['school']);
  bool get isAdmin => role != 'EMPLOYEE';
  bool can(String permission) => (data['permissions'] as List).contains(permission);
}

final apiProvider = Provider<Api>((ref) => throw UnimplementedError('diisi di main'));

/// Naik setiap kali tersambung lagi, supaya semua data dimuat ulang.
final _onlineAgain = StateProvider((ref) => 0);

class SessionNotifier extends AsyncNotifier<Session?> {
  @override
  Future<Session?> build() async {
    final api = ref.watch(apiProvider);
    api.onSignedOut = () => state = const AsyncData(null);
    final timer = Timer.periodic(const Duration(seconds: 15), (_) { if (api.offline.value) reconnect(); });
    ref.onDispose(timer.cancel);
    if (!api.hasSession) return null;
    final me = api.cachedMe;
    if (me != null) {
      // Langsung terbuka dengan identitas terakhir, juga tanpa internet. Hak akses tetap diperiksa server.
      unawaited(Future.microtask(reconnect));
      return Session(me);
    }
    if (!await api.refresh()) return null;
    return Session(await api.loadMe());
  }

  Future<void> reload() async => state = AsyncData(Session(await ref.read(apiProvider).loadMe()));

  bool _connecting = false;
  /// Menyegarkan identitas; setelah sempat offline, semua data ikut dimuat ulang.
  Future<void> reconnect() async {
    final api = ref.read(apiProvider);
    if (_connecting || !api.hasSession) return;
    _connecting = true;
    final was = api.offline.value;
    try {
      if (await api.refresh()) {
        await reload();
        if (was) ref.read(_onlineAgain.notifier).state++;
      }
    } on ApiException {
      // Dicoba lagi oleh pengatur waktu.
    } finally {
      _connecting = false;
    }
  }

  Future<bool> resume() async {
    if (!await ref.read(apiProvider).resume()) return false;
    await reload();
    return true;
  }

  Future<bool> login(String username, String password, String? code) async {
    if (!await ref.read(apiProvider).login(username, password, code)) return false;
    await reload();
    return true;
  }

  Future<void> logout({bool remember = false}) async {
    await ref.read(apiProvider).logout(remember: remember);
    state = const AsyncData(null);
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Session?>(SessionNotifier.new);

/// Data GET apa pun; terikat pada sesi supaya data akun lama tidak terbawa.
final fetchProvider = FutureProvider.autoDispose.family<dynamic, String>((ref, path) {
  ref.watch(sessionProvider.select((s) => s.valueOrNull?.username));
  ref.watch(_onlineAgain);
  return ref.watch(apiProvider).get(path);
});

/// Absensi terbaru yang diterima lewat WebSocket.
class LiveFeed extends Notifier<List<Json>> {
  @override
  List<Json> build() {
    final user = ref.watch(sessionProvider.select((s) => s.valueOrNull?.username));
    if (user == null) return const [];
    final rt = Realtime(ref.watch(apiProvider), (event, data) {
      if (event == 'attendance') {
        state = [asJson(data), ...state].take(50).toList();
        ref.invalidate(fetchProvider);
      } else {
        ref.invalidate(fetchProvider);
      }
    });
    rt.start();
    ref.onDispose(rt.stop);
    return const [];
  }
}

final liveProvider = NotifierProvider<LiveFeed, List<Json>>(LiveFeed.new);
