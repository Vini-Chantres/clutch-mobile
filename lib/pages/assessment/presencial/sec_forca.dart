import 'package:material_ui/material_ui.dart';

import '../../../assessment/presencial_catalog.dart';
import '../../../assessment/presencial_session.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/motion.dart';
import '../../../theme/tokens.dart';
import 'presencial_parts.dart';

/// `SecForca.razor`: os testes indicados primeiro (na reavaliação, os mesmos de antes), o
/// resto em "Mais testes". Abdominal e sentar-levantar contam para baixo e abrem o campo no
/// fim; prancha conta para cima e grava os segundos.
class SecForca extends StatefulWidget {
  const SecForca({super.key});

  @override
  State<SecForca> createState() => _SecForcaState();
}

typedef _Test = ({String key, String name, String audience, bool indicated, String? cls, List<Widget> fields});

class _SecForcaState extends State<SecForca> {
  bool _more = false;

  static const _pushMods = [('completa', 'Completa'), ('joelhos', 'Joelhos')];

  List<_Test> _tests(PresencialSession s) {
    final d = s.draft;
    final pres = s.preview?.presencial;
    bool had(String key) => s.lastValue(key) != null;
    String? grip() {
      final right = s.numOf('grip_d');
      if (right == null) return null;
      final left = s.numOf('grip_e') ?? 0;
      final best = right > left ? right : left;
      return best < (s.sex == 'M' ? 27 : 16) ? 'Força baixa' : 'Adequada';
    }

    final rm = pres?.teste('rm')?.resultado;
    final rmSelected = [?d.rmEx];

    Widget labeled(String label, Widget field) => Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [Text(label, style: TextStyle(color: context.colors.textMuted)), field],
        );

    return [
      (
        key: 'grip',
        name: 'Preensão manual',
        audience: 'Todos · essencial 60+',
        indicated: true,
        cls: grip(),
        fields: [
          labeled('D', const NumField('grip_d', label: 'Preensão D', unit: 'kg', small: true)),
          labeled('E', const NumField('grip_e', label: 'Preensão E', unit: 'kg', small: true)),
        ],
      ),
      (
        key: 'push',
        name: 'Flexão de braço',
        audience: 'Adultos 20–69',
        indicated: true,
        cls: pres?.teste('flexao')?.classificacao,
        fields: [
          PaSeg(
            options: _pushMods,
            value: d.pushMod,
            onChanged: (v) => d.pushMod = v ?? 'completa',
            allowClear: false,
            label: 'Tipo de flexão',
          ),
          const NumField('push', label: 'Flexões', unit: 'reps', decimals: 0, small: true),
        ],
      ),
      (
        key: 'situp',
        name: 'Abdominal 1 min',
        audience: 'Adultos',
        indicated: true,
        cls: null,
        fields: const [
          PaTimer(seconds: 60, field: 'situp'),
          NumField('situp', label: 'Abdominais', unit: 'reps', decimals: 0, small: true),
        ],
      ),
      (
        key: 'plank',
        name: 'Prancha',
        audience: 'Todos',
        indicated: true,
        cls: null,
        fields: const [
          PaTimer(field: 'plank'),
          NumField('plank', label: 'Prancha', unit: 's', decimals: 0, small: true),
        ],
      ),
      (
        key: 'rm',
        name: '1RM estimado',
        audience: 'Quem já treina',
        indicated: d.status == 'Treinando' || s.re,
        cls: rm == null ? null : '1RM ≈ ${fmtDec(rm, 0)} kg',
        fields: [
          PaChips(
            options: PresencialCatalog.rmExercises,
            selected: rmSelected,
            multi: false,
            onChange: () => d.rmEx = rmSelected.firstOrNull,
          ),
          labeled('Carga', const NumField('rm_kg', label: 'Carga', unit: 'kg', small: true)),
          labeled('Reps', const NumField('rm_reps', label: 'Repetições', decimals: 0, small: true)),
        ],
      ),
      (
        key: 'jump',
        name: 'Salto vertical',
        audience: 'Atletas e ativos',
        indicated: s.re ? had('jump') : (d.freq ?? 0) >= 4,
        cls: null,
        fields: const [NumField('jump', label: 'Salto vertical', unit: 'cm', small: true)],
      ),
      (
        key: 'sts',
        name: 'Sentar e levantar 30 s',
        audience: '60+ e sedentários',
        indicated: (s.age ?? 0) >= 60,
        cls: null,
        fields: const [
          PaTimer(seconds: 30, field: 'sts'),
          NumField('sts', label: 'Sentar e levantar', unit: 'reps', decimals: 0, small: true),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    final tests = _tests(s);
    final indicated = tests.where((t) => t.indicated).toList();
    final others = tests.where((t) => !t.indicated).toList();

    Widget row(_Test t, bool first) {
      // Na classe do 1RM o número vem junto: mono no texto inteiro (regra 3).
      final isRm = t.cls?.startsWith('1RM') ?? false;
      return Container(
        key: ValueKey('test-${t.key}'),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.x1,
          children: [
            Row(
              children: [
                Expanded(child: Text(t.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w700))),
                if (t.cls != null)
                  isRm
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                          decoration: BoxDecoration(color: c.good, borderRadius: BorderRadius.circular(AppRadius.pill)),
                          child: Text(t.cls!, style: mono(context, size: 12, weight: FontWeight.w700, color: c.bg)),
                        )
                      : PaCls(t.cls!)
                else
                  PaTag(t.audience),
              ],
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.x1,
              runSpacing: AppSpace.x1,
              children: t.fields,
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        PaHead(
          'Força e resistência',
          s.re
              ? 'Os mesmos testes de ${s.lastDate} primeiro. Os outros ficam guardados embaixo.'
              : 'Indicados para ${s.firstName} primeiro. Faça só os que quiser; vazio não aparece.',
        ),
        PaCard(children: [
          for (final (i, t) in indicated.indexed) row(t, i == 0),
          if (others.isNotEmpty) ...[
            Semantics(
              button: true,
              expanded: _more,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _more = !_more),
                child: Container(
                  constraints: const BoxConstraints(minHeight: kMinTouch),
                  alignment: Alignment.centerLeft,
                  child: Text.rich(TextSpan(
                      style: TextStyle(color: c.accent, fontWeight: FontWeight.w600),
                      children: [
                        TextSpan(text: '${_more ? '▾' : '▸'} Mais testes ('),
                        monoSpan('${others.length}'),
                        const TextSpan(text: ')'),
                      ])),
                ),
              ),
            ),
            AnimatedSize(
              duration: AppMotion.of(context, AppMotion.base),
              curve: AppMotion.standard,
              alignment: Alignment.topCenter,
              child: _more
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [for (final (i, t) in others.indexed) row(t, i == 0)],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ]),
      ],
    );
  }
}
