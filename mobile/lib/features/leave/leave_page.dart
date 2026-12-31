import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';

class LeavePage extends ConsumerWidget {
  const LeavePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView(padding: const EdgeInsets.all(18), children: [
        const Text('Pengajuan', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const Gap(14),
        const LeaveButtons(),
        const Gap(18),
        Fetch('/leaves/mine', builder: (_, d) {
          final l = asList(d);
          if (l.isEmpty) return const EmptyState('Belum ada pengajuan sakit atau izin.');
          return Column(children: [
            for (final r in l)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [Expanded(child: Text(r['type'] == 'SICK' ? 'Sakit' : 'Izin', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))), Pill.request(r['status'] as String)]),
                      const Gap(6),
                      Text(r['startDate'] == r['endDate'] ? tanggalIso(r['startDate'] as String) : '${tanggalIso(r['startDate'] as String)} s.d. ${tanggalIso(r['endDate'] as String)}'),
                      if (r['startTime'] != null) Text('${r['startTime']} - ${r['endTime']}'),
                      Text(r['reason'] as String, style: const TextStyle(color: AppColors.muted)),
                      if (r['decisionNote'] != null) Text('Catatan: ${r['decisionNote']}'),
                    ]),
                  ),
              ),
          ]);
        }),
      ]);
}

/// Sudah absen hari ini berarti tidak sakit dan tidak izin, jadi keduanya ditutup. Server menolak hal yang sama.
bool attendedToday(dynamic today) => today is Map && today['record'] is Map && (today['record'] as Map)['checkIn'] != null;

/// Hari ini sudah sakit atau izin: pengajuan berikutnya mulai dari besok.
bool _onLeave(dynamic today) => today is Map && today['leave'] != null;

class LeaveButtons extends ConsumerWidget {
  const LeaveButtons({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(fetchProvider('/attendance/today')), closed = !today.hasValue || attendedToday(today.value);
    void open(String type, {bool later = false}) => showForm<void>(context, type == 'SICK' ? 'Pengajuan sakit' : 'Pengajuan izin', LeaveForm(type: type, later: later || _onLeave(today.value)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: closed ? null : () => open('SICK'), icon: const Icon(Icons.medical_services_outlined), label: const Text('Sakit'))),
        const Gap(),
        Expanded(child: OutlinedButton.icon(onPressed: closed ? null : () => open('LEAVE'), icon: const Icon(Icons.event_note_outlined), label: const Text('Izin'))),
      ]),
      if (attendedToday(today.value)) ...[
        const Gap(8),
        const Text('Ditutup karena Anda sudah absen hari ini.', style: TextStyle(color: AppColors.muted)),
        Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => open('LEAVE', later: true), child: const Text('Ajukan izin untuk hari lain'))),
      ],
    ]);
  }
}

class LeaveForm extends ConsumerStatefulWidget {
  const LeaveForm({super.key, required this.type, this.later = false});
  final String type;
  final bool later; // hari ini sudah absen atau sudah izin, mulai dari besok
  @override
  ConsumerState<LeaveForm> createState() => _LeaveFormState();
}

class _LeaveFormState extends ConsumerState<LeaveForm> {
  late final _first = DateUtils.dateOnly(DateTime.now()).add(Duration(days: widget.later ? 1 : -30));
  late DateTimeRange _range = widget.later ? DateTimeRange(start: _first, end: _first) : DateTimeRange(start: DateTime.now(), end: DateTime.now());
  TimeOfDay? _from, _to;
  Uint8List? _photo;
  final _form = GlobalKey<FormState>(), _reason = TextEditingController(), _note = TextEditingController();
  @override
  void dispose() {
    _reason.dispose();
    _note.dispose();
    super.dispose();
  }

  String _hm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final f = await ImagePicker().pickImage(source: source, maxWidth: 2000, maxHeight: 2000, imageQuality: 82);
      if (f == null) return;
      final b = await f.readAsBytes();
      if (mounted) setState(() => _photo = b);
    } catch (_) {
      if (mounted) toast(context, 'Foto tidak dapat dibuka. Periksa izin aplikasi', error: true);
    }
  }

  Future<void> _hours() async {
    final a = await showTimePicker(context: context, initialTime: _from ?? const TimeOfDay(hour: 9, minute: 0), helpText: 'Mulai izin');
    if (a == null || !mounted) return;
    final b = await showTimePicker(context: context, initialTime: _to ?? TimeOfDay(hour: (a.hour + 1) % 24, minute: a.minute), helpText: 'Selesai izin');
    if (b != null) setState(() { _from = a; _to = b; });
  }

  @override
  Widget build(BuildContext context) {
    final one = DateUtils.isSameDay(_range.start, _range.end), days = _range.duration.inDays + 1;
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton.icon(
          onPressed: () async {
            final r = await showDateRangePicker(context: context, initialDateRange: _range, firstDate: _first, lastDate: DateTime.now().add(const Duration(days: 365)));
            if (r != null) setState(() { _range = r; if (!DateUtils.isSameDay(r.start, r.end)) { _from = null; _to = null; } });
          },
          icon: const Icon(Icons.date_range), label: Text(one ? tanggal(_range.start) : '${ymd(_range.start)} s.d. ${ymd(_range.end)} ($days hari)'),
        ),
        if (widget.type == 'LEAVE' && one) ...[
          const Gap(),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _hours, icon: const Icon(Icons.schedule), label: Text(_from == null ? 'Sehari penuh (ubah ke per jam)' : '${_hm(_from!)} - ${_hm(_to!)}'))),
            if (_from != null) IconButton(tooltip: 'Kembali ke sehari penuh', onPressed: () => setState(() { _from = null; _to = null; }), icon: const Icon(Icons.close)),
          ]),
        ],
        const Gap(),
        TextFormField(controller: _reason, minLines: 2, maxLines: 4, maxLength: 500, decoration: InputDecoration(labelText: widget.type == 'SICK' ? 'Keterangan sakit' : 'Alasan izin'), validator: (v) => (v ?? '').trim().length < 5 ? 'Minimal 5 karakter' : null),
        TextFormField(controller: _note, decoration: const InputDecoration(labelText: 'Catatan tambahan (opsional)')),
        const Gap(),
        if (_photo != null)
          Stack(alignment: Alignment.topRight, children: [
            ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(_photo!, height: 170, width: double.infinity, fit: BoxFit.cover)),
            IconButton.filled(tooltip: 'Hapus foto', onPressed: () => setState(() => _photo = null), icon: const Icon(Icons.close)),
          ])
        else
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: () => _pickPhoto(ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: const Text('Foto bukti'))),
            const Gap(),
            Expanded(child: OutlinedButton.icon(onPressed: () => _pickPhoto(ImageSource.gallery), icon: const Icon(Icons.image_outlined), label: const Text('Galeri'))),
          ]),
        const Gap(16),
        BusyButton(
          label: 'Kirim pengajuan',
          onPressed: () async {
            if (!_form.currentState!.validate()) return;
            final ok = await run(context, ref, () => ref.read(apiProvider).upload('/leaves', 'file', [?_photo], {
                  'type': widget.type, 'startDate': ymd(_range.start), 'endDate': ymd(_range.end), 'reason': _reason.text.trim(),
                  if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(), if (_from != null) 'startTime': _hm(_from!), if (_to != null) 'endTime': _hm(_to!),
                }), ok: 'Pengajuan terkirim');
            if (ok && context.mounted) Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}
