// Flutter (its desktop build): a ListView of 100,000 rows in three columns, scrolled as
// bench.nim's "list" scene (common.h): 8 pixels a frame for 600 frames after a second at rest.
// tools/benchnative.py makes a Flutter project round it (flutter create) and builds it.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

final started = Stopwatch()..start();

double cpuMs() {
  // (utime and stime, clock ticks of 10 ms: /proc/self/stat's 14th and 15th fields)
  try {
    final f = File('/proc/self/stat').readAsStringSync();
    final p = f.substring(f.lastIndexOf(')') + 2).split(' ');
    return (int.parse(p[11]) + int.parse(p[12])) * 10.0;
  } catch (_) {
    return 0;
  }
}

void main() => runApp(const MaterialApp(home: Bench()));

class Bench extends StatefulWidget {
  const Bench({super.key});
  @override
  State<Bench> createState() => _BenchState();
}

class _BenchState extends State<Bench> with SingleTickerProviderStateMixin {
  final scroll = ScrollController();
  late final Ticker ticker;
  int phase = 0, n = 0;
  double firstMs = 0, cpu0 = 0, restUntil = 0;

  @override
  void initState() {
    super.initState();
    ticker = createTicker((_) {
      final t = started.elapsedMicroseconds / 1000;
      if (phase == 0) {
        firstMs = t;
        restUntil = t + 1000;
        phase = 1;
      } else if (phase == 1) {
        if (t >= restUntil) { phase = 2; n = 0; cpu0 = cpuMs(); }
      } else if (phase == 2) {
        scroll.jumpTo(scroll.offset + 8);
        if (++n >= 600) {
          stdout.writeln('{"kit":"Flutter","scene":"list","startupMs":${firstMs.round()},'
              '"cpuMsPerFrame":${((cpuMs() - cpu0) / 600).toStringAsFixed(3)},'
              '"peakKb":${ProcessInfo.maxRss ~/ 1024}}');
          exit(0);
        }
      }
    })..start();
  }

  @override
  Widget build(BuildContext context) => ListView.builder(
        controller: scroll,
        itemCount: 100000,
        itemExtent: 20,
        itemBuilder: (_, i) => Row(children: [
          SizedBox(width: 90, child: Text('12:${(i ~/ 60 % 60).toString().padLeft(2, '0')}:${(i % 60).toString().padLeft(2, '0')}')),
          SizedBox(width: 60, child: Text(i % 7 == 0 ? 'WARN' : 'INFO')),
          Expanded(child: Text('Request $i served in ${i % 97} ms')),
        ]),
      );
}
