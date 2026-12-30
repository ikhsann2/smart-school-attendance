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

class SessionNotifier extends AsyncNotifier<Session?> {
  @override
  Future<Session?> build() async {
    final api = ref.watch(apiProvider);
    api.onSignedOut = () => state = const AsyncData(null);
    if (!api.hasSession) return null;
    if (!await api.refresh()) return null;
    return Session(asJson(await api.get('/auth/me')));
  }

  Future<void> reload() async => state = AsyncData(Session(asJson(await ref.read(apiProvider).get('/auth/me'))));

  Future<bool> login(String username, String password, String? code) async {
    if (!await ref.read(apiProvider).login(username, password, code)) return false;
    await reload();
    return true;
  }

  Future<void> logout() async {
    await ref.read(apiProvider).logout();
    state = const AsyncData(null);
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Session?>(SessionNotifier.new);

/// Sekolah yang dipilih Super Admin. null berarti semua sekolah.
final schoolFilterProvider = StateProvider<String?>((ref) => null);

/// Data GET apa pun; terikat pada sesi supaya data akun lama tidak terbawa.
final fetchProvider = FutureProvider.autoDispose.family<dynamic, String>((ref, path) {
  ref.watch(sessionProvider.select((s) => s.valueOrNull?.username));
  return ref.watch(apiProvider).get(path);
});

/// Menempelkan filter sekolah pada alamat.
String withSchool(WidgetRef ref, String path) {
  final id = ref.watch(schoolFilterProvider);
  return id == null ? path : '$path${path.contains('?') ? '&' : '?'}schoolId=$id';
}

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
        ref.invalidate(fetchProvider('/notifications'));
      }
    });
    rt.start();
    ref.onDispose(rt.stop);
    return const [];
  }
}

final liveProvider = NotifierProvider<LiveFeed, List<Json>>(LiveFeed.new);
