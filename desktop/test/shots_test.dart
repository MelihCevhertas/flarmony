// The app's screens drawn to pictures (PLAN-FLUTTER §6): with FLARMONY_SHOTS=<folder>, what flarmony printed for the
// window's read-only commands (<folder>/in/<command>.txt) is shown on every page, light and dark, and each page is
// written as <folder>/out/<page>-<look>.png with real fonts; what the drawing said (an overflow, an exception) goes to
// <folder>/out/errors.txt. It never fails: it is for looking at. Without FLARMONY_SHOTS it is skipped.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/host.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Only the read-only commands, from their files; anything else does nothing here.
class ShotsCli implements Cli {
  ShotsCli(this.dir);

  final String dir;

  String _file(List<String> args) => switch (args) {
        ['snapshot'] => 'snapshot',
        ['usage', '--records'] => 'usage',
        ['quota', '--records'] => 'quota',
        ['tasks'] => 'tasks',
        ['lessons', 'list', _] => 'lessons',
        ['stats', '--records'] => 'stats',
        ['score', '--records'] => 'score',
        ['timeline', '--hours', _] => 'timeline',
        ['work', final p] => 'work-$p',
        _ => '',
      };

  @override
  Future<CliResult> run(List<String> args, {String? input}) async {
    final name = _file(args);
    final f = File('$dir/in/$name.txt');
    if (name.isEmpty || !f.existsSync()) return const CliResult(1, 'not drawn');
    return CliResult(0, utf8.decode(f.readAsBytesSync(), allowMalformed: true));
  }
}

class ShotsHost extends Host {
  @override
  Future<String> stamp(List<String> paths) async => '';

  @override
  void beep() {}

  @override
  Future<bool> open(String target) async => true;
}

Future<void> loadFont(String family, String path) async {
  final f = File(path);
  if (!f.existsSync()) return;
  final bytes = f.readAsBytesSync();
  final loader = FontLoader(family)..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

void main() {
  final dir = Platform.environment['FLARMONY_SHOTS'] ?? '';
  final skip = dir.isEmpty || !File('$dir/in/snapshot.txt').existsSync() ? 'no FLARMONY_SHOTS' : null;

  testWidgets('the screens, drawn', (tester) async {
    final errors = StringBuffer();
    final was = FlutterError.onError;
    FlutterError.onError = (d) => errors.writeln('${d.exceptionAsString()}\n${d.context ?? ''}\n');
    try {
      await tester.runAsync(() async {
        // Arial for the words (the test font draws boxes); Flutter's own Material icons, from the SDK flutter_tester is in
        await loadFont('Arial', '/System/Library/Fonts/Supplemental/Arial.ttf');
        await loadFont('Arial', '/usr/share/fonts/truetype/msttcorefonts/Arial.ttf');
        await loadFont('monospace', '/System/Library/Fonts/Supplemental/Courier New.ttf');
        final exe = Platform.resolvedExecutable;
        final i = exe.indexOf('/bin/cache/');
        if (i > 0) await loadFont('MaterialIcons', '${exe.substring(0, i)}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
      });
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1;
      Directory('$dir/out').createSync(recursive: true);
      // 3.0.144: and other machines' pages, from inputs laid beside (<folder>/extra/<name>/in), each as <name>-<page>-<look>
      final extra = Directory('$dir/extra');
      final others = [if (extra.existsSync()) for (final d in extra.listSync().whereType<Directory>()) d.path];
      for (final from in [dir, ...others]) {
      final prefix = from == dir ? '' : '${from.split('/').last}-';
      Lang.owner = '';
      final m = Model(ShotsCli(from), host: ShotsHost());
      final shot = GlobalKey();
      await tester.runAsync(() async {
        await m.refresh();
        await m.refreshUsage();
        await m.loadTimeline();
      });
      final first = m.projects.isEmpty ? '' : m.projects.first.name;
      if (first.isNotEmpty) await tester.runAsync(() => m.loadWork(first));
      for (final look in ['light', 'dark']) {
        m.setAppearance(look);
        // overview-long: the whole overview in one tall window (3.0.116: its cards below the fold)
        for (final (name, tab, high) in [
          ('overview', 0, 820.0),
          ('overview-long', 0, 2600.0),
          ('timeline', 4, 820.0),
          ('timeline-long', 4, 1300.0), // 3.0.118: the limits under the lanes
          ('questions', 2, 820.0),
          ('events', 3, 820.0),
          ('audit', 6, 820.0),
          ('audit-long', 6, 1800.0), // 3.0.119: the picks, the auditors, the month, how it works
          ('settings', 5, 820.0),
          // 3.0.117: each of the project page's tabs
          ('project', 1, 820.0),
          ('project-work', 1, 1400.0),
          ('project-asks', 1, 820.0),
          ('project-reviewer', 1, 820.0),
          ('project-settings', 1, 1700.0),
        ]) {
          tester.view.physicalSize = Size(1280, high);
          if (tab == 1) {
            if (first.isEmpty) continue;
            m.selectedProject = first;
            m.prefs.projectSection = name == 'project' ? 'general' : name.substring('project-'.length);
          }
          m.tab = tab;
          await tester.pumpWidget(RepaintBoundary(key: shot, child: FlarmonyApp(model: m, autoStart: false, fontFamily: 'Arial')));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.runAsync(() async {
            final boundary = shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image = await boundary.toImage();
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            if (png != null) File('$dir/out/$prefix$name-$look.png').writeAsBytesSync(png.buffer.asUint8List());
          });
          errors.writeln('== $prefix$name-$look');
        }
      }
      }
    } catch (e, s) {
      errors.writeln('the drawing stopped: $e\n$s');
    } finally {
      FlutterError.onError = was;
      File('$dir/out/errors.txt').writeAsStringSync(errors.toString());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }
  }, skip: skip != null);
}
