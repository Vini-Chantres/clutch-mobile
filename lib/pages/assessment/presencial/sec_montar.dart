import 'package:material_ui/material_ui.dart';

import '../../../assessment/presencial_catalog.dart';
import '../../../assessment/presencial_session.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/surfaces.dart';
import 'presencial_parts.dart';

/// `SecMontar.razor`: passo 0, o que avaliar hoje. Predefinições e liga/desliga por seção
/// com o tempo estimado. O que ficar de fora não aparece para o aluno nem no relatório.
class SecMontar extends StatelessWidget {
  const SecMontar({super.key, this.myDefault});

  /// "Meu padrão" salvo pelo profissional (nulo = o padrão do app).
  final List<String>? myDefault;

  static int minutes(PresencialSession s, String key) {
    final d = s.draft;
    return switch (key) {
      'saude' => s.re ? 2 : 4,
      'hoje' => 3,
      'comp' => 1 + (PresencialCatalog.protocolByKey(d.method)?.minutes ?? 4) + (d.bia && d.method != 'bio' ? 2 : 0),
      'med' => d.lados ? 5 : 3,
      'fotos' => 2,
      'post' => 4,
      'forca' => 7,
      'cardio' => PresencialCatalog.cardio.where((c) => c.key == d.cardio).firstOrNull?.minutes ?? 10,
      _ => 0,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    final d = s.draft;
    final presets = PresencialCatalog.presets(s.lastDate, s.last?.presencial?.secoes, myDefault);
    final total = s.selected.fold<int>(0, (a, k) => a + minutes(s, k));
    final last = s.last;
    final lastProtocol = PresencialCatalog.protocolByApi(last?.composition?.bodyFatMethod);
    final sexText = s.sex == 'F' ? 'mulher' : s.sex == 'M' ? 'homem' : 'sexo não informado';

    void toggle(String key) {
      if (!d.sel.remove(key)) d.sel.add(key);
      // Mudou à mão: vira personalizado (o resultado oferece salvar como Meu padrão).
      d.preset = 'personalizado';
      s.edit();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        PaCard(children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.pill)),
                  child: Text(s.firstName.isEmpty ? '' : s.firstName.substring(0, 1),
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w800, fontSize: 18)),
                ),
              ),
              const SizedBox(width: AppSpace.x2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PaH2(s.avaliado.nome, bottom: 0),
                    Text.rich(
                      TextSpan(style: TextStyle(color: c.textMuted, fontSize: 13.6), children: [
                        if (s.age != null) ...[monoSpan('${s.age}'), const TextSpan(text: ' anos · ')],
                        TextSpan(text: sexText),
                        if (s.avaliado.altura != null) ...[
                          const TextSpan(text: ' · '),
                          monoSpan(fmtDec(s.avaliado.altura!, 0)),
                          monoSpan(' cm'),
                        ],
                      ]),
                    ),
                    Text.rich(
                      TextSpan(style: TextStyle(color: c.textMuted, fontSize: 13.6), children: [
                        if (last != null) ...[
                          const TextSpan(text: 'Última presencial '),
                          monoSpan(s.lastDate!),
                          if (lastProtocol != null) TextSpan(text: ' · ${lastProtocol.name}'),
                        ] else
                          const TextSpan(text: '1ª avaliação presencial'),
                      ]),
                    ),
                    if (s.age == null || s.sex == null)
                      PaNote('Sem sexo ou data de nascimento no perfil: % de gordura e classificações por idade ficam de fora.',
                          color: c.above),
                  ],
                ),
              ),
            ],
          ),
        ]),
        PaHead('O que vai avaliar hoje?',
            'Desligue o que não fizer. O que ficar de fora não aparece para ${s.firstName} nem no relatório.'),
        Wrap(
          spacing: AppSpace.x1,
          children: [
            for (final preset in presets)
              ChipButton(
                selected: d.preset == preset.key,
                onPressed: () {
                  d.preset = preset.key;
                  d.sel = [...?preset.sections];
                  s.edit();
                },
                child: Text(preset.name),
              ),
          ],
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < PresencialCatalog.sections.length; i++)
                _secRow(context, s, PresencialCatalog.sections[i], i == 0, toggle),
            ],
          ),
        ),
        AppCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tempo estimado', style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                    Text.rich(TextSpan(style: TextStyle(color: c.textMuted, fontSize: 13.6), children: [
                      monoSpan('${d.sel.length}'),
                      const TextSpan(text: ' de '),
                      monoSpan('8'),
                      const TextSpan(text: ' seções'),
                      if (s.re && d.preset == 'igual') ...[
                        const TextSpan(text: ' · mesmos protocolos de '),
                        monoSpan(s.lastDate!),
                      ],
                    ])),
                  ],
                ),
              ),
              Text.rich(TextSpan(children: [
                TextSpan(text: '$total', style: mono(context, size: 32, weight: FontWeight.w700)),
                TextSpan(text: 'min', style: mono(context, size: 12.8, color: c.textMuted)),
              ])),
            ],
          ),
        ),
      ],
    );
  }

  Widget _secRow(BuildContext context, PresencialSession s, PresencialSection section, bool first, void Function(String) toggle) {
    final c = context.colors;
    final on = s.draft.sel.contains(section.key);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => toggle(section.key),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
        decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(section.name, style: TextStyle(color: on ? c.text : c.textMuted, fontWeight: FontWeight.w700)),
                  Text(section.detail, style: TextStyle(color: c.textMuted, fontSize: 13.6)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text.rich(TextSpan(style: mono(context, size: 13.6, color: c.textMuted), children: [
              TextSpan(text: '${minutes(s, section.key)}'),
              const TextSpan(text: 'min', style: TextStyle(fontSize: 11.2)),
            ])),
            const SizedBox(width: 12),
            PaSwitch(value: on, onChanged: (_) => toggle(section.key), label: section.name),
          ],
        ),
      ),
    );
  }
}
