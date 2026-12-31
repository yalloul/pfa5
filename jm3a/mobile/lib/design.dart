import "dart:async";

import "api.dart";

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
    const symbols = [
      Icons.circle_outlined,
      Icons.grass_outlined,
      Icons.breakfast_dining_outlined,
      Icons.water_drop_outlined,
      Icons.kitchen_outlined,
      Icons.eco_outlined,
      Icons.egg_outlined,
      Icons.spa_outlined,
      Icons.hive_outlined,
    ];
    final i = index;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xffeef0e6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        i != null && i >= 0 && i < symbols.length
            ? symbols[i]
            : Icons.shopping_bag_outlined,
        color: const Color(0xff344b39),
        size: size * .45,
      ),
    );
  }
}

class NeighborhoodArtwork extends StatelessWidget {
  const NeighborhoodArtwork({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xff153d38),
    child: CustomPaint(painter: _NeighborhoodRoute()),
  );
}

class _NeighborhoodRoute extends CustomPainter {
  const _NeighborhoodRoute();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * .48, 0)
      ..lineTo(size.width * .62, size.height * .26)
      ..lineTo(size.width * .83, size.height * .26)
      ..lineTo(size.width * .91, size.height * .49)
      ..lineTo(size.width, size.height * .49);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xff81b49a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    for (final point in [
      Offset(size.width * .62, size.height * .26),
      Offset(size.width * .91, size.height * .49),
    ]) {
      canvas.drawCircle(point, 8, Paint()..color = const Color(0xffe8d99c));
      canvas.drawCircle(point, 3, Paint()..color = const Color(0xff153d38));
    }
  }

  @override
  bool shouldRepaint(covariant _NeighborhoodRoute oldDelegate) => false;
}
