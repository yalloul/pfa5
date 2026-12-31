import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import 'geo.dart';

enum _Phase { ready, riding, arrived, finished }

class DeliveryPresentation extends StatefulWidget {
  const DeliveryPresentation({super.key});

  @override
  State<DeliveryPresentation> createState() => _DeliveryPresentationState();
}

class _DeliveryPresentationState extends State<DeliveryPresentation> {
  static const recipients = [
    (name: 'Nadia', code: '458216'),
    (name: 'Youssef', code: '301795'),
    (name: 'Salma', code: '672843'),
  ];
  Timer? timer;
  var phase = _Phase.ready;
  final checked = <String>{};
  List<LatLng> course = [];
  List<double> distance = [];
  List<Map<String, double>> planned = [];
  var step = 0;
  var run = 0;
  bool loadFailed = false;

  @override
  void initState() {
    super.initState();
    loadRoute();
  }

  Future<void> loadRoute() async {
    try {
      final raw = jsonDecode(
        await rootBundle.loadString('assets/carrefour-tabriquet.json'),
      ) as List;
      final points = [
        for (final row in raw)
          LatLng((row[1] as num).toDouble(), (row[0] as num).toDouble()),
      ];
      if (points.length < 2) throw const FormatException();
      final lengths = [0.0];
      for (int i = 1; i < points.length; i++) {
        lengths.add(lengths.last + const Distance()(points[i - 1], points[i]));
      }
      if (!mounted) return;
      setState(() {
        course = points;
        distance = lengths;
        planned = [
          for (final point in points)
            {'point_lat': point.latitude, 'point_lon': point.longitude},
        ];
        loadFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => loadFailed = true);
    }
  }

  LatLng get position => pointAtStep(step);

  void start() {
    setState(() => phase = _Phase.riding);
    timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (step == 24) {
        arrive();
      } else {
        setState(() => step++);
      }
    });
  }

  void arrive() {
    timer?.cancel();
    setState(() {
      step = 25;
      phase = _Phase.arrived;
    });
  }

  void reset() {
    timer?.cancel();
    setState(() {
      step = 0;
      run++;
      checked.clear();
      phase = _Phase.ready;
    });
  }

  Future<void> verify(({String name, String code}) recipient) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _DemoCodeDialog(name: recipient.name, expected: recipient.code),
    );
    if (!mounted || accepted != true || phase != _Phase.arrived) return;
    setState(() {
      checked.add(recipient.name);
      if (checked.length == recipients.length) phase = _Phase.finished;
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = switch (phase) {
      _Phase.ready => 'Au départ de Carrefour',
      _Phase.riding => 'En route · ${step * 4} %',
      _Phase.arrived => 'Arrivé au point de remise',
      _Phase.finished => 'Les trois paniers ont été remis',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Simulation de livraison')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Carrefour Salé → Salé-Tabriquet',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text(status),
              const SizedBox(height: 12),
              if (loadFailed)
                OutlinedButton(
                  onPressed: loadRoute,
                  child: const Text('Recharger le trajet'),
                )
              else if (course.isEmpty)
                const LinearProgressIndicator()
              else
                DeliveryMap(
                  key: ValueKey(run),
                  data: {
                    'simulated': true,
                    'latitude': position.latitude,
                    'longitude': position.longitude,
                    'drop_lat': course.last.latitude,
                    'drop_lon': course.last.longitude,
                    'planned_route': planned,
                    'trace': [
                      for (var i = 0; i <= step; i++)
                        _tracePoint(pointAtStep(i)),
                    ],
                  },
                ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: phase == _Phase.ready && course.isNotEmpty
                        ? start
                        : null,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Simuler la livraison'),
                  ),
                  OutlinedButton.icon(
                    onPressed: phase == _Phase.riding ? arrive : null,
                    icon: const Icon(Icons.fast_forward),
                    label: const Text('Accélérer : aller à la remise'),
                  ),
                  OutlinedButton.icon(
                    onPressed: phase == _Phase.ready ? null : reset,
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Recommencer'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Remise des paniers',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final recipient in recipients)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(recipient.name),
                  subtitle: Text(
                    checked.contains(recipient.name)
                        ? 'Panier remis'
                        : phase == _Phase.arrived
                        ? 'Code de démonstration ${recipient.code}'
                        : 'En attente de la remise',
                  ),
                  trailing: OutlinedButton(
                    onPressed:
                        phase == _Phase.arrived &&
                            !checked.contains(recipient.name)
                        ? () => verify(recipient)
                        : null,
                    child: Text(
                      checked.contains(recipient.name)
                          ? 'Vérifié'
                          : 'Saisir le code',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Map<String, double> _tracePoint(LatLng point) => {
    'point_lat': point.latitude,
    'point_lon': point.longitude,
  };

  LatLng pointAtStep(int index) {
    if (index == 0) return course.first;
    if (index == 25) return course.last;
    final target = distance.last * index / 25;
    final next = distance.indexWhere((value) => value >= target);
    final previous = next - 1;
    final a = course[previous], b = course[next];
    final fraction =
        (target - distance[previous]) / (distance[next] - distance[previous]);
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * fraction,
      a.longitude + (b.longitude - a.longitude) * fraction,
    );
  }
}

class _DemoCodeDialog extends StatefulWidget {
  const _DemoCodeDialog({required this.name, required this.expected});

  final String name;
  final String expected;

  @override
  State<_DemoCodeDialog> createState() => _DemoCodeDialogState();
}

class _DemoCodeDialogState extends State<_DemoCodeDialog> {
  final form = GlobalKey<FormState>();
  final digits = TextEditingController();

  @override
  void dispose() {
    digits.dispose();
    super.dispose();
  }

  void submit() {
    if (form.currentState!.validate()) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text('Remise à ${widget.name}'),
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText('Code client fictif · ${widget.expected}'),
          const SizedBox(height: 12),
          TextFormField(
            controller: digits,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 6,
            decoration: const InputDecoration(labelText: 'Code à six chiffres'),
            validator: (value) {
              if (value?.length != 6) return 'Saisis les six chiffres.';
              if (value != widget.expected) {
                return 'Code incorrect pour ce panier.';
              }
              return null;
            },
            onFieldSubmitted: (_) => submit(),
          ),
          TextButton(
            onPressed: () {
              digits.text = widget.expected;
              form.currentState?.validate();
            },
            child: const Text('Insérer le code de démo'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Annuler'),
      ),
      FilledButton(onPressed: submit, child: const Text('Confirmer la remise')),
    ],
  );
}
