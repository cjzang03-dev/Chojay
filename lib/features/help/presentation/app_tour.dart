import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_theme.dart';

/// Bumped by Profile → App tour; the shell that is showing listens and
/// replays the tour.
final appTourRequestProvider = StateProvider<int>((ref) => 0);

/// One stop on the tour: which part of the screen to highlight and what to
/// say about it.
class TourStep {
  const TourStep({required this.target, required this.title, required this.body});

  /// Returns the on-screen area to highlight, or null to skip this step
  /// (e.g. the widget isn't on screen).
  final Rect? Function() target;
  final String title;
  final String body;
}

/// A first-run walkthrough: dims the screen, cuts a highlight around one real
/// icon at a time and explains it in a bubble, with Skip and Next.
class AppTour {
  AppTour._();

  static const _seenKey = 'app_tour_seen_v1';

  // Attached to the widgets the tour points at. Only one shell (traveller or
  // partner) is on screen at a time, so each key is mounted once.
  static final bellKey = GlobalKey(debugLabel: 'tour-bell');
  static final searchKey = GlobalKey(debugLabel: 'tour-search');
  static final filterKey = GlobalKey(debugLabel: 'tour-filter');

  static Rect? rectOf(GlobalKey key, {double pad = 6}) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    final topLeft = box.localToGlobal(Offset.zero);
    return (topLeft & box.size).inflate(pad);
  }

  /// The [index]-th of [count] equal slots of the bottom menu.
  static Rect? navItemRect(GlobalKey navKey, int index, int count) {
    final bar = rectOf(navKey, pad: 0);
    if (bar == null) return null;
    final w = bar.width / count;
    return Rect.fromLTWH(bar.left + w * index, bar.top, w, bar.height).deflate(4);
  }

  /// Shows the tour once per install.
  static Future<void> showOnce(BuildContext context, List<TourStep> steps) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_seenKey) ?? false) return;
    if (!context.mounted) return;
    await show(context, steps);
    await prefs.setBool(_seenKey, true);
  }

  /// Shows the tour now (also used to replay it from Profile).
  static Future<void> show(BuildContext context, List<TourStep> steps) {
    final done = Completer<void>();
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _TourOverlay(
        steps: steps,
        onFinish: () {
          entry.remove();
          if (!done.isCompleted) done.complete();
        },
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(entry);
    return done.future;
  }
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({required this.steps, required this.onFinish});
  final List<TourStep> steps;
  final VoidCallback onFinish;

  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay> {
  late final List<TourStep> _steps;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    // Leave out stops whose icon isn't on this screen.
    _steps = widget.steps.where((s) => s.target() != null).toList();
    if (_steps.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => widget.onFinish());
  }

  void _next() {
    if (_i >= _steps.length - 1) {
      widget.onFinish();
    } else {
      setState(() => _i++);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_steps.isEmpty) return const SizedBox.shrink();
    final step = _steps[_i];
    final hole = step.target() ?? Rect.zero;
    final size = MediaQuery.of(context).size;
    final last = _i == _steps.length - 1;
    // Put the bubble below the highlight when it's in the top half of the
    // screen, above it otherwise.
    final below = hole.center.dy < size.height / 2;
    const bubbleWidth = 300.0;
    final left = (hole.center.dx - bubbleWidth / 2).clamp(16.0, size.width - bubbleWidth - 16);

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          // Tapping the dimmed area moves on, like Next.
          Positioned.fill(
            child: GestureDetector(
              onTap: _next,
              child: CustomPaint(painter: _DimPainter(hole)),
            ),
          ),
          Positioned(
            left: left,
            width: bubbleWidth,
            top: below ? hole.bottom + 12 : null,
            bottom: below ? null : size.height - hole.top + 12,
            child: Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 6))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(step.title,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.himalayanGreenDark)),
                    const SizedBox(height: 4),
                    Text(step.body, style: const TextStyle(color: AppColors.stoneGrey, height: 1.45)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text('${_i + 1} of ${_steps.length}',
                            style: const TextStyle(fontSize: 12, color: AppColors.stoneGrey)),
                        const Spacer(),
                        if (!last)
                          TextButton(
                            onPressed: widget.onFinish,
                            child: const Text('Skip', style: TextStyle(color: AppColors.stoneGrey)),
                          ),
                        TextButton(
                          onPressed: _next,
                          child: Text(last ? 'Done' : 'Next',
                              style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.himalayanGreen)),
                        ),
                      ],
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
}

class _DimPainter extends CustomPainter {
  _DimPainter(this.hole);
  final Rect hole;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Path()..addRect(Offset.zero & size);
    final cut = Path()..addRRect(RRect.fromRectAndRadius(hole, const Radius.circular(14)));
    canvas.drawPath(
      Path.combine(PathOperation.difference, screen, cut),
      Paint()..color = const Color(0xB3000000),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(hole, const Radius.circular(14)),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_DimPainter old) => old.hole != hole;
}
