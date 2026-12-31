import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'admin_shell.dart';

const _days = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];

class SchedulesPage extends ConsumerWidget {
  const SchedulesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final school = schoolId(ref), edit = ref.watch(sessionProvider).valueOrNull!.can('schedule.manage');
    return AdminPage(
      actions: [if (edit) FilledButton.icon(onPressed: () => showForm<void>(context, 'Buat jadwal', ScheduleForm(school)), icon: const Icon(Icons.add), label: const Text('Buat jadwal'))],
      children: [
        const Text('Yang lebih khusus diutamakan: karyawan, lalu jabatan, lalu jenjang, lalu seluruh sekolah. Tanggal khusus mengalahkan semuanya. Perubahan berlaku mulai hari ini.', style: TextStyle(color: AppColors.muted)),
        const Gap(14),
        Fetch('/schedules?schoolId=$school', builder: (_, d) {
          final l = asList(d);
          if (l.isEmpty) return const EmptyState('Belum ada jadwal. Tanpa jadwal, karyawan tidak bisa absen.', icon: Icons.schedule);
          return Panel(padding: EdgeInsets.zero, child: Column(children: [
            for (final s in l) ...[
              ListTile(
                title: Text('${s['name']}, ${s['date'] != null ? tanggalIso((s['date'] as String).substring(0, 10)) : _days[s['weekday'] as int]}', style: TextStyle(fontWeight: FontWeight.w600, color: s['effectiveTo'] == null ? AppColors.text : AppColors.muted)),
                subtitle: Text('${s['isHoliday'] == true ? 'Libur' : '${s['startTime']} - ${s['endTime']}, toleransi ${s['lateToleranceMin']} menit, istirahat ${s['breakMin']} menit'}\nUntuk ${s['employee'] != null ? asJson(s['employee'])['fullName'] : s['position'] != null ? asJson(s['position'])['name'] : s['level'] != null ? 'jenjang ${asJson(s['level'])['code']}' : 'seluruh sekolah'}${s['effectiveTo'] != null ? ', berakhir ${(s['effectiveTo'] as String).substring(0, 10)}' : ''}'),
                isThreeLine: true,
                trailing: edit && s['effectiveTo'] == null ? IconButton(tooltip: 'Akhiri', icon: const Icon(Icons.event_busy), onPressed: () async {
                  if (await confirm(context, 'Akhiri jadwal?', 'Jadwal berhenti mulai hari ini. Laporan lama tidak berubah.', 'Akhiri') && context.mounted) await run(context, ref, () => ref.read(apiProvider).post('/schedules/${s['id']}/end'), ok: 'Jadwal diakhiri');
                }) : null,
              ),
              const Divider(),
            ],
          ]));
        }),
      ],
    );
  }
}

class ScheduleForm extends ConsumerStatefulWidget {
  const ScheduleForm(this.school, {super.key});
  final String school;
  @override
  ConsumerState<ScheduleForm> createState() => _ScheduleFormState();
}

class _ScheduleFormState extends ConsumerState<ScheduleForm> {
  final _form = GlobalKey<FormState>(), _name = TextEditingController(text: 'Jadwal reguler'), _late = TextEditingController(text: '0'), _break = TextEditingController(text: '0'), _open = TextEditingController(text: '90'), _closeIn = TextEditingController(text: '240'), _closeOut = TextEditingController(text: '360');
  String _target = 'SCHOOL';
  String? _position, _level;
  final _employees = <String>{};
  final _week = <int>{1, 2, 3, 4, 5};
  bool _special = false, _holiday = false;
  DateTime _date = DateTime.now();
  TimeOfDay _in = const TimeOfDay(hour: 7, minute: 0), _out = const TimeOfDay(hour: 14, minute: 0);
  @override
  void dispose() {
    for (final c in [_name, _late, _break, _open, _closeIn, _closeOut]) {
      c.dispose();
    }
    super.dispose();
  }

  String _hm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  Widget _num(TextEditingController c, String label, int max) => SizedBox(width: 200, child: TextFormField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label), validator: (v) { final n = int.tryParse(v ?? ''); return n == null || n < 0 || n > max ? '0 sampai $max' : null; }));
  Future<void> _pick(bool start) async {
    final t = await showTimePicker(context: context, initialTime: start ? _in : _out);
    if (t != null) setState(() => start ? _in = t : _out = t);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (!_special && _week.isEmpty) return toast(context, 'Pilih minimal satu hari', error: true);
    if (_target == 'LEVEL' && _level == null) return toast(context, 'Pilih jenjang', error: true);
    if (_target == 'POSITION' && _position == null) return toast(context, 'Pilih jabatan', error: true);
    if (_target == 'EMPLOYEE' && _employees.isEmpty) return toast(context, 'Pilih karyawan', error: true);
    final ok = await run(context, ref, () => ref.read(apiProvider).post('/schedules', {
          'schoolId': widget.school, 'name': _name.text.trim(), if (_target == 'LEVEL') 'levelId': _level, if (_target == 'POSITION') 'positionId': _position, if (_target == 'EMPLOYEE') 'employeeIds': _employees.toList(),
          if (_special) 'date': ymd(_date) else 'weekdays': _week.toList(), 'isHoliday': _holiday, 'startTime': _hm(_in), 'endTime': _hm(_out), 'lateToleranceMin': int.parse(_late.text), 'breakMin': int.parse(_break.text),
          'openBeforeMin': int.parse(_open.text), 'closeAfterStartMin': int.parse(_closeIn.text), 'checkOutUntilMin': int.parse(_closeOut.text),
        }), ok: 'Jadwal disimpan');
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Nama jadwal atau shift'), validator: wajib),
          const Gap(),
          DropdownButtonFormField<String>(initialValue: _target, decoration: const InputDecoration(labelText: 'Berlaku untuk'), onChanged: (v) => setState(() => _target = v!), items: const [DropdownMenuItem(value: 'SCHOOL', child: Text('Seluruh sekolah')), DropdownMenuItem(value: 'LEVEL', child: Text('Satu jenjang')), DropdownMenuItem(value: 'POSITION', child: Text('Satu jabatan')), DropdownMenuItem(value: 'EMPLOYEE', child: Text('Karyawan tertentu'))]),
          const Gap(),
          if (_target == 'LEVEL') Fetch('/reference', lines: 1, builder: (_, d) => DropdownButtonFormField<String>(initialValue: _level, decoration: const InputDecoration(labelText: 'Jenjang'), onChanged: (v) => _level = v, items: [for (final l in asList(asJson(d)['levels'])) DropdownMenuItem(value: l['id'] as String, child: Text('${l['code']} - ${l['name']}'))])),
          if (_target == 'POSITION') Fetch('/reference', lines: 1, builder: (_, d) => DropdownButtonFormField<String>(initialValue: _position, decoration: const InputDecoration(labelText: 'Jabatan'), onChanged: (v) => _position = v, items: [for (final p in asList(asJson(d)['positions'])) DropdownMenuItem(value: p['id'] as String, child: Text(p['name'] as String))])),
          if (_target == 'EMPLOYEE') Fetch('/employees?page=1&schoolId=${widget.school}', lines: 1, builder: (_, d) => Wrap(spacing: 6, runSpacing: 6, children: [for (final e in asList(asJson(d)['items'])) FilterChip(label: Text(e['fullName'] as String), selected: _employees.contains(e['id']), onSelected: (v) => setState(() => v ? _employees.add(e['id'] as String) : _employees.remove(e['id'])))])),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _special, onChanged: (v) => setState(() => _special = v), title: const Text('Hanya satu tanggal'), subtitle: const Text('Untuk hari libur atau kegiatan sekolah')),
          if (_special)
            OutlinedButton.icon(onPressed: () async { final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 730))); if (d != null) setState(() => _date = d); }, icon: const Icon(Icons.event), label: Text(tanggal(_date)))
          else
            Wrap(spacing: 6, runSpacing: 6, children: [for (final i in [1, 2, 3, 4, 5, 6, 0]) FilterChip(label: Text(_days[i]), selected: _week.contains(i), onSelected: (v) => setState(() => v ? _week.add(i) : _week.remove(i)))]),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _holiday, onChanged: (v) => setState(() => _holiday = v), title: const Text('Hari libur')),
          if (!_holiday) ...[
            Row(children: [Expanded(child: OutlinedButton(onPressed: () => _pick(true), child: Text('Masuk ${_hm(_in)}'))), const Gap(), Expanded(child: OutlinedButton(onPressed: () => _pick(false), child: Text('Pulang ${_hm(_out)}')))]),
            const Gap(14),
            Wrap(spacing: 12, runSpacing: 12, children: [_num(_late, 'Toleransi telat (menit)', 120), _num(_break, 'Istirahat (menit)', 240), _num(_open, 'Buka sebelum masuk (menit)', 720), _num(_closeIn, 'Tutup setelah masuk (menit)', 1440), _num(_closeOut, 'Batas absen pulang (menit)', 720)]),
          ],
          const Gap(18),
          BusyButton(label: 'Simpan jadwal', onPressed: _save),
        ]),
      );
}
