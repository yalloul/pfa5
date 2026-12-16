import "dart:async";

import "api.dart";

import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

const ink = Color(0xff111b36);
const royal = Color(0xff2447dc);
const paper = Color(0xfff7f6f1);
const quiet = Color(0xff536078);
const lime = Color(0xffd9f681);
const mist = Color(0xffe8edff);
const border = Color(0xffe3e5e9);

ThemeData jmTheme() => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(seedColor: royal, surface: Colors.white),
  scaffoldBackgroundColor: paper,
  appBarTheme: const AppBarTheme(
    backgroundColor: paper,
    foregroundColor: ink,
    elevation: 0,
  ),
  splashFactory: InkRipple.splashFactory,
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: royal,
      foregroundColor: Colors.white,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      textStyle: const TextStyle(fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      foregroundColor: ink,
      minimumSize: const Size(44, 45),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      side: const BorderSide(color: border),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: paper,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: border),
    ),
  ),
  textTheme: const TextTheme(
    headlineLarge: TextStyle(
      fontSize: 42,
      height: 1.01,
      fontWeight: FontWeight.w900,
      letterSpacing: -2.0,
      color: ink,
    ),
    headlineMedium: TextStyle(
      fontSize: 29,
      height: 1.08,
      fontWeight: FontWeight.w800,
      letterSpacing: -.85,
      color: ink,
    ),
    titleLarge: TextStyle(
      fontSize: 21,
      fontWeight: FontWeight.w800,
      letterSpacing: -.35,
      color: ink,
    ),
    titleMedium: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: ink,
    ),
    bodyLarge: TextStyle(fontSize: 16, height: 1.35, color: ink),
    bodyMedium: TextStyle(fontSize: 14, height: 1.35, color: ink),
  ),
);

class Brand extends StatelessWidget {
  const Brand({super.key, this.light = false});
  final bool light;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: light ? lime : royal,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(
          Icons.hub_rounded,
          color: light ? ink : Colors.white,
          size: 22,
        ),
      ),
      const SizedBox(width: 9),
      Text(
        'Jm3a',
        style: TextStyle(
          color: light ? Colors.white : ink,
          fontSize: 25,
          fontWeight: FontWeight.w900,
          letterSpacing: -1.4,
        ),
      ),
    ],
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color = Colors.white,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(23),
      border: Border.all(color: color == Colors.white ? border : color),
    ),
    child: child,
  );
}

class Tag extends StatelessWidget {
  const Tag(
    this.label, {
    super.key,
    this.icon,
    this.color = mist,
    this.foreground = ink,
  });
  final String label;
  final IconData? icon;
  final Color color, foreground;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: foreground),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: foreground,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

class EmptyView extends StatelessWidget {
  const EmptyView(
    this.title,
    this.detail, {
    super.key,
    this.icon = Icons.explore_outlined,
    this.action,
  });
  final String title, detail;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: royal, size: 30),
        const SizedBox(height: 9),
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 5),
        Text(detail, style: const TextStyle(color: quiet)),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    ),
  );
}

class Entrance extends StatefulWidget {
  const Entrance({super.key});
  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 970),
  )..forward();
  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return ColoredBox(
      color: royal,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 210,
              height: 170,
              child: AnimatedBuilder(
                animation: motion,
                builder: (context, child) {
                  final t = reduced
                      ? 1.0
                      : Curves.easeOutCubic.transform(motion.value);
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, .0017)
                            ..translateByDouble(
                              (i - 1) * (145 - 104 * t),
                              19.0 * (i - 1) * (i - 1) * (1 - t),
                              i * 8.0,
                              1,
                            )
                            ..rotateY((1 - t) * 3.4 + (i - 1) * .33)
                            ..rotateX(.22)
                            ..rotateZ((i - 1) * .12),
                          child: Container(
                            width: 83,
                            height: 87,
                            decoration: BoxDecoration(
                              color: [
                                const Color(0xffffbd9f),
                                lime,
                                const Color(0xff8da0ff),
                              ][i],
                              border: Border.all(color: ink, width: 4),
                              borderRadius: BorderRadius.circular(23),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x51000000),
                                  blurRadius: 17,
                                  offset: Offset(0, 14),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: ProductPicture(
                                index: [0, 2, 4][i],
                                size: 75,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            const Brand(light: true),
          ],
        ),
      ),
    );
  }
}

class RouteVisual extends StatelessWidget {
  const RouteVisual({
    super.key,
    required this.progress,
    required this.simulated,
    this.latitude,
    this.longitude,
    this.trace = const [],
  });
  final int progress;
  final bool simulated;
  final num? latitude, longitude;
  final List<(double, double)> trace;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(21),
    child: AspectRatio(
      aspectRatio: 2.15,
      child: Stack(
        fit: StackFit.expand,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: progress / 100),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 650),
            builder: (context, value, _) =>
                CustomPaint(painter: _RoutePaint(value, simulated, trace)),
          ),
          Positioned(
            top: 12,
            left: 12,
            child: Tag(
              simulated
                  ? 'Simulation · trajet indicatif'
                  : 'GPS · tracé schématique',
              icon: Icons.sensors,
              color: Colors.white,
            ),
          ),
          if (!simulated && latitude != null && longitude != null)
            Positioned(
              left: 12,
              bottom: 10,
              child: Tag(
                '${latitude!.toStringAsFixed(5)}, ${longitude!.toStringAsFixed(5)}',
                icon: Icons.my_location,
                color: Colors.white,
              ),
            ),
        ],
      ),
    ),
  );
}

class _RoutePaint extends CustomPainter {
  _RoutePaint(this.progress, this.simulated, this.trace);
  final double progress;
  final bool simulated;
  final List<(double, double)> trace;
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xffe8ede5));
    final block = Paint()..color = const Color(0xffd8e8d9);
    for (var x = 0; x < 9; x++) {
      for (var y = 0; y < 5; y++) {
        final a = x * s.width / 8 - 15 * y, b = y * s.height / 5;
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(a + 5, b + 6, s.width / 8 - 12, s.height / 5 - 14),
            const Radius.circular(5),
          ),
          block,
        );
      }
    }
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < 5; i++) {
      final y = i * s.height / 5;
      c.drawLine(Offset(0, y), Offset(s.width, y), road);
    }
    final route = Path()
      ..moveTo(s.width * .13, s.height * .76)
      ..lineTo(s.width * .34, s.height * .76)
      ..quadraticBezierTo(
        s.width * .41,
        s.height * .76,
        s.width * .43,
        s.height * .60,
      )
      ..lineTo(s.width * .48, s.height * .49)
      ..lineTo(s.width * .65, s.height * .49)
      ..quadraticBezierTo(
        s.width * .71,
        s.height * .49,
        s.width * .74,
        s.height * .36,
      )
      ..lineTo(s.width * .87, s.height * .36);
    if (!simulated) {
      drawGps(c, s);
      return;
    }
    c.drawPath(
      route,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );
    c.drawPath(
      route,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xff9caee5),
    );
    final metric = route.computeMetrics().first;
    final distance = metric.length * progress.clamp(0.0, 1.0);
    c.drawPath(
      metric.extractPath(0, distance),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = royal,
    );
    final rider = metric.getTangentForOffset(math.max(0, distance))!.position;
    final point = Offset(s.width * .87, s.height * .36);
    c.drawCircle(point, 9, Paint()..color = ink);
    c.drawCircle(point, 3, Paint()..color = lime);
    c.drawCircle(rider, 13, Paint()..color = Colors.white);
    c.drawCircle(rider, 8, Paint()..color = royal);
  }

  void drawGps(Canvas canvas, Size size) {
    var current = Offset(size.width * .55, size.height * .56);
    if (trace.length > 1) {
      final latitudes = trace.map((e) => e.$1);
      final longitudes = trace.map((e) => e.$2);
      final north = latitudes.reduce(math.max),
          south = latitudes.reduce(math.min);
      final east = longitudes.reduce(math.max),
          west = longitudes.reduce(math.min);
      final scale = math.min(
        size.width * .76 / math.max(east - west, .0003),
        size.height * .47 / math.max(north - south, .0003),
      );
      final geometry = Path();
      for (final (i, (lat, lon)) in trace.indexed) {
        current = Offset(
          size.width * .5 + (lon - (east + west) / 2) * scale,
          size.height * .56 + ((north + south) / 2 - lat) * scale,
        );
        if (i == 0) {
          geometry.moveTo(current.dx, current.dy);
        } else {
          geometry.lineTo(current.dx, current.dy);
        }
      }
      canvas.drawPath(
        geometry,
        Paint()
          ..color = royal
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
    }
    canvas.drawCircle(
      current,
      17,
      Paint()..color = royal.withValues(alpha: .17),
    );
    canvas.drawCircle(current, 7, Paint()..color = royal);
  }

  @override
  bool shouldRepaint(covariant _RoutePaint old) =>
      old.progress != progress ||
      old.simulated != simulated ||
      old.trace != trace;
}

void notice(BuildContext context, Object message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('$message'), behavior: SnackBarBehavior.floating),
  );
}

Future<T?> openSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 190),
              reverseDuration: Duration(milliseconds: 145),
            ),
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: paper,
      builder: (context) => flipPage(
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .90,
            maxWidth: 760,
          ),
          child: child,
        ),
        ModalRoute.of(context)!.animation!,
      ),
    );

class DataFeed extends StatefulWidget {
  const DataFeed({
    super.key,
    required this.title,
    required this.load,
    required this.row,
    required this.emptyTitle,
    required this.emptyDetail,
    this.subtitle,
    this.header,
    this.action,
    this.interval = 7,
  });
  final String title, emptyTitle, emptyDetail;
  final String? subtitle;
  final int interval;
  final Future<List<Data>> Function() load;
  final Widget Function(BuildContext, Data, VoidCallback) row;
  final Widget? header;
  final Widget Function(VoidCallback)? action;
  @override
  State<DataFeed> createState() => _DataFeedState();
}

class _DataFeedState extends State<DataFeed> {
  List<Data>? records;
  Timer? timer;
  bool fetching = false;
  String? error;
  @override
  void initState() {
    super.initState();
    reload();
    timer = Timer.periodic(Duration(seconds: widget.interval), (_) => reload());
  }

  Future<void> reload() async {
    if (fetching) return;
    fetching = true;
    try {
      final fresh = await widget.load();
      if (mounted) {
        setState(() {
          records = fresh;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      fetching = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: reload,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(17, 12, 17, 22),
      children: [
        if (widget.header != null) ...[
          widget.header!,
          const SizedBox(height: 19),
        ],
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 14,
          runSpacing: 8,
          children: [
            Text(
              widget.title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            if (widget.action != null) widget.action!(reload),
          ],
        ),
        if (widget.subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(widget.subtitle!, style: const TextStyle(color: quiet)),
          ),
        const SizedBox(height: 15),
        if (error != null) ...[
          EmptyView(
            records == null
                ? 'Connexion momentanément indisponible'
                : 'Actualisation interrompue',
            error!,
            icon: Icons.cloud_off_outlined,
            action: TextButton(
              onPressed: reload,
              child: const Text('Réessayer'),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (records == null && error == null)
          const Padding(
            padding: EdgeInsets.all(22),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (records?.isEmpty == true)
          EmptyView(widget.emptyTitle, widget.emptyDetail)
        else
          for (final item in records ?? <Data>[])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: widget.row(context, item, reload),
            ),
      ],
    ),
  );
}

Widget flipPage(Widget child, Animation<double> a) => AnimatedBuilder(
  animation: a,
  child: child,
  builder: (context, page) {
    if (MediaQuery.disableAnimationsOf(context)) return page!;
    final t = Curves.easeOutCubic.transform(a.value);
    return Opacity(
      opacity: t,
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, .0011)
          ..rotateY((1 - t) * .28)
          ..rotateX((1 - t) * .08)
          ..scaleByDouble(.94 + .06 * t, .94 + .06 * t, 1, 1),
        child: page,
      ),
    );
  },
);

class ProductPicture extends StatelessWidget {
  const ProductPicture({super.key, required this.index, this.size = 92});
  final int? index;
  final double size;
  @override
  Widget build(BuildContext context) {
    final i = index;
    if (i == null || i < 0 || i > 8) {
      return const Icon(Icons.shopping_bag_outlined, color: royal);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox.square(
        dimension: size,
        child: OverflowBox(
          maxWidth: size * 3,
          maxHeight: size * 3,
          minWidth: size * 3,
          minHeight: size * 3,
          alignment: Alignment((i % 3 - 1).toDouble(), (i ~/ 3 - 1).toDouble()),
          child: Image.asset(
            'assets/produits.png',
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }
}
