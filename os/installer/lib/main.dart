// Вместе OS — установщик. Тёмный/роза/снег, шаги, безопасная разметка.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

const kBg = Color(0xFF0F0F0F);
const kCard = Color(0xFF1F1F1F);
const kCardHi = Color(0xFF2A2A2A);
const kOutline = Color(0xFF333333);
const kText = Color(0xFFF2F2F2);
const kDim = Color(0xFFA8A8A8);
const kFaint = Color(0xFF6F6F6F);
const kAccent = Color(0xFFE8A0B5);
const kDanger = Color(0xFFEF5350);
const kSuccess = Color(0xFF66BB6A);

const _f = 'Inter';
const tTitle = TextStyle(fontFamily: _f, fontSize: 40, fontWeight: FontWeight.w700, color: kText, decoration: TextDecoration.none);
const tHead = TextStyle(fontFamily: _f, fontSize: 24, fontWeight: FontWeight.w600, color: kText, decoration: TextDecoration.none);
const tBody = TextStyle(fontFamily: _f, fontSize: 18, color: kText, decoration: TextDecoration.none);
const tDim = TextStyle(fontFamily: _f, fontSize: 16, color: kDim, decoration: TextDecoration.none);

void main() => runApp(const InstallerApp());

class InstallerApp extends StatelessWidget {
  const InstallerApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: kBg,
          colorScheme: const ColorScheme.dark(primary: kAccent, surface: kCard),
        ),
        home: const Installer(),
      );
}

class Installer extends StatefulWidget {
  const Installer({super.key});
  @override
  State<Installer> createState() => _InstallerState();
}

class _InstallerState extends State<Installer> {
  int step = 0;
  List<Map<String, dynamic>> disks = [];
  String? disk;
  String mode = 'free'; // free | whole
  String user = 'vmeste';
  String pass = 'vmeste';
  bool busy = false;
  String log = '';
  double progress = 0;
  String? error;
  bool hasWindows = false;

  @override
  void initState() {
    super.initState();
    _loadDisks();
  }

  Future<void> _loadDisks() async {
    try {
      final r = await Process.run('lsblk', ['-J', '-o', 'NAME,SIZE,TYPE,FSTYPE,MODEL']);
      final j = jsonDecode(r.stdout as String);
      final list = (j['blockdevices'] as List? ?? []);
      final out = <Map<String, dynamic>>[];
      bool win = false;
      for (final d in list) {
        final m = Map<String, dynamic>.from(d as Map);
        if (m['type'] != 'disk') continue;
        final children = (m['children'] as List? ?? []);
        bool ntfs = false;
        for (final c in children) {
          final cm = Map<String, dynamic>.from(c as Map);
          if ((cm['fstype'] ?? '') == 'ntfs') ntfs = true;
        }
        if (ntfs) win = true;
        out.add({'name': '/dev/${m['name']}', 'size': m['size'], 'model': m['model'] ?? '', 'ntfs': ntfs});
      }
      setState(() {
        disks = out;
        hasWindows = win;
        disk = out.isNotEmpty ? out.first['name'] as String : null;
      });
    } catch (e) {
      setState(() => error = 'Не удалось прочитать диски: $e');
    }
  }

  Future<void> _install() async {
    setState(() {
      busy = true;
      error = null;
      log = '';
      progress = 0;
      step = 3;
    });
    final script = '/opt/vmeste-installer/install.sh';
    try {
      final p = await Process.start('sudo', [
        'bash', script, mode, disk ?? '', user, pass,
      ]);
      p.stdout.transform(utf8.decoder).listen((s) => _append(s));
      p.stderr.transform(utf8.decoder).listen((s) => _append(s));
      final code = await p.exitCode;
      if (code == 0) {
        setState(() {
          progress = 1;
          step = 4;
        });
      } else {
        setState(() {
          error = 'Установка завершилась с кодом $code';
          busy = false;
        });
      }
    } catch (e) {
      setState(() {
        error = 'Не удалось запустить установку: $e';
        busy = false;
      });
    }
  }

  void _append(String s) {
    setState(() {
      log += s;
      if (log.length > 6000) log = log.substring(log.length - 6000);
      final m = RegExp(r'PROGRESS (\d+)').firstMatch(s);
      if (m != null) progress = (int.parse(m.group(1)!) / 100).clamp(0, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const SnowBg(),
          SafeArea(
            child: Center(
              child: SizedBox(
                width: 860,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.favorite_rounded, color: kAccent, size: 34),
                      const SizedBox(width: 12),
                      Text('Вместе OS', style: tTitle),
                      const Spacer(),
                      Text('установка', style: tDim),
                    ]),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.all(28),
                      decoration: BoxDecoration(
                        color: kCard.withOpacity(0.92),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: kOutline),
                      ),
                      child: _body(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    switch (step) {
      case 0:
        return _welcome();
      case 1:
        return _target();
      case 2:
        return _user();
      case 3:
        return _installing();
      default:
        return _done();
    }
  }

  Widget _btn(String label, VoidCallback? onTap, {bool primary = false, bool danger = false}) {
    return FocusableActionDetector(
      autofocus: true,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          onTap?.call();
          return null;
        })
      },
      child: GestureDetector(
        onTap: onTap,
        child: Builder(builder: (ctx) {
          final foc = Focus.of(ctx).hasFocus;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
            decoration: BoxDecoration(
              color: primary ? kAccent : danger ? kDanger.withOpacity(0.2) : kCardHi,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: foc ? Colors.white : (danger ? kDanger : kOutline), width: foc ? 3 : 1),
            ),
            child: Text(label,
                style: tBody.copyWith(
                    fontWeight: FontWeight.w600,
                    color: primary ? Colors.black : danger ? kDanger : kText)),
          );
        }),
      ),
    );
  }

  Widget _welcome() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Добро пожаловать', style: tHead),
        const SizedBox(height: 12),
        Text('Вместе OS — домашний ТВ-лаунчер: задачи, покупки, смены, бюджет, '
            'браузер, VPN и новогоднее настроение. Установка займёт несколько минут.', style: tDim),
        const SizedBox(height: 12),
        Text(hasWindows
            ? 'Обнаружена Windows. Мы НЕ трогаем её разделы и данные — ставимся только в свободное место.'
            : 'Чистый диск (VM). Можно использовать весь диск.', style: tDim),
        const SizedBox(height: 24),
        _btn('Начать', () => setState(() => step = 1), primary: true),
      ]);

  Widget _target() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Куда ставим', style: tHead),
        const SizedBox(height: 12),
        for (final d in disks)
          GestureDetector(
            onTap: () => setState(() => disk = d['name'] as String),
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: disk == d['name'] ? kAccent.withOpacity(0.18) : kCardHi,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: disk == d['name'] ? kAccent : kOutline),
              ),
              child: Row(children: [
                Icon(d['ntfs'] == true ? Icons.window : Icons.storage, color: kDim),
                const SizedBox(width: 12),
                Expanded(child: Text('${d['name']}  •  ${d['size']}  ${d['model']}', style: tBody)),
                if (d['ntfs'] == true) Text('Windows — не трогаем', style: tDim),
              ]),
            ),
          ),
        const SizedBox(height: 8),
        Row(children: [
          _modeChip('Свободное место (безопасно)', 'free'),
          const SizedBox(width: 10),
          _modeChip('Весь диск (только чистая VM)', 'whole'),
        ]),
        const SizedBox(height: 20),
        Row(children: [
          _btn('Назад', () => setState(() => step = 0)),
          const SizedBox(width: 12),
          _btn('Далее', () => setState(() => step = 2), primary: true),
        ]),
      ]);

  Widget _modeChip(String label, String v) => GestureDetector(
        onTap: () => setState(() => mode = v),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: mode == v ? kAccent.withOpacity(0.2) : kCardHi,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: mode == v ? kAccent : kOutline),
          ),
          child: Text(label, style: tDim.copyWith(color: kText)),
        ),
      );

  Widget _user() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Пользователь', style: tHead),
        const SizedBox(height: 12),
        TextField(
          controller: TextEditingController(text: user),
          onChanged: (v) => user = v,
          style: tBody,
          decoration: _dec('Имя пользователя'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: TextEditingController(text: pass),
          onChanged: (v) => pass = v,
          obscureText: true,
          style: tBody,
          decoration: _dec('Пароль'),
        ),
        const SizedBox(height: 20),
        Row(children: [
          _btn('Назад', () => setState(() => step = 1)),
          const SizedBox(width: 12),
          _btn('Установить', _install, primary: true),
        ]),
      ]);

  InputDecoration _dec(String l) => InputDecoration(
        labelText: l,
        labelStyle: tDim,
        filled: true,
        fillColor: kCardHi,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kOutline)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kAccent, width: 2)),
      );

  Widget _installing() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Устанавливаем…', style: tHead),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: progress, minHeight: 10, color: kAccent, backgroundColor: kCardHi),
        ),
        const SizedBox(height: 8),
        Text('${(progress * 100).round()}%', style: tDim),
        const SizedBox(height: 12),
        Container(
          height: 220,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: kOutline)),
          child: SingleChildScrollView(
            reverse: true,
            child: Text(log, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: kDim, decoration: TextDecoration.none)),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(error!, style: tDim.copyWith(color: kDanger)),
        ],
      ]);

  Widget _done() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.check_circle_rounded, color: kSuccess, size: 56),
        const SizedBox(height: 12),
        Text('Готово!', style: tHead),
        const SizedBox(height: 8),
        Text('Вместе OS установлена. Перезагрузись — и попадёшь в лаунчер.', style: tDim),
        const SizedBox(height: 20),
        _btn('Перезагрузить', () => Process.run('sudo', ['reboot']), primary: true),
      ]);
}

class SnowBg extends StatefulWidget {
  const SnowBg({super.key});
  @override
  State<SnowBg> createState() => _SnowBgState();
}

class _SnowBgState extends State<SnowBg> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  final rnd = math.Random(7);
  late final List<List<double>> fl = List.generate(70, (_) => [rnd.nextDouble(), rnd.nextDouble(), 1 + rnd.nextDouble() * 3, 0.0006 + rnd.nextDouble() * 0.0015]);
  @override
  void dispose() { c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        builder: (_, __) => CustomPaint(size: Size.infinite, painter: _Snow(fl)),
      );
}

class _Snow extends CustomPainter {
  final List<List<double>> fl;
  _Snow(this.fl);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    for (final f in fl) {
      f[1] += f[3];
      if (f[1] > 1.05) { f[1] = -0.05; f[0] = math.Random().nextDouble(); }
      p.color = Colors.white.withOpacity(0.3 + 0.4 * (f[2] / 4));
      canvas.drawCircle(Offset(f[0] * size.width, f[1] * size.height), f[2], p);
    }
  }
  @override
  bool shouldRepaint(covariant _Snow old) => true;
}
