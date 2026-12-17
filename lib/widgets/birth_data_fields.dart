import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'buttons.dart';
import 'form.dart';

/// `BirthDataFields.razor`: data de nascimento e sexo do aluno, obrigatórios no cadastro.
/// Mesmo bloco do "Cadastrar aluno" do personal e do cadastro por convite.
class BirthDataFields extends StatefulWidget {
  const BirthDataFields({
    super.key,
    required this.dateOfBirth,
    required this.onDateChanged,
    required this.sex,
    required this.onSexChanged,
    this.disabled = false,
  });

  final DateTime? dateOfBirth;
  final ValueChanged<DateTime?> onDateChanged;
  final String? sex;
  final ValueChanged<String> onSexChanged;
  final bool disabled;

  static const options = [('male', 'Masc.'), ('female', 'Fem.')];

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  static int? ageOf(DateTime? birth, DateTime today) {
    if (birth == null) return null;
    final hadBirthday = today.month > birth.month || (today.month == birth.month && today.day >= birth.day);
    return today.year - birth.year - (hadBirthday ? 0 : 1);
  }

  /// Mesma regra da API: os dois obrigatórios, idade de 5 a 100 anos. `null` = ok.
  static String? validate(DateTime? birth, String? sex, DateTime today) {
    if (birth == null) return 'Informe a data de nascimento.';
    final age = ageOf(birth, today)!;
    if (age < 5 || age > 100) return 'A idade deve ficar entre 5 e 100 anos.';
    if (sex == null || sex.isEmpty) return 'Informe o sexo.';
    return null;
  }

  @override
  State<BirthDataFields> createState() => _BirthDataFieldsState();
}

class _BirthDataFieldsState extends State<BirthDataFields> {
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(BirthDataFields old) {
    super.didUpdateWidget(old);
    if (old.dateOfBirth != widget.dateOfBirth) _sync();
  }

  void _sync() {
    final d = widget.dateOfBirth;
    _text.text = d == null
        ? ''
        : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year.toString().padLeft(4, '0')}';
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final today = BirthDataFields._today();
    final first = DateTime(today.year - 100, today.month, today.day);
    final last = DateTime(today.year - 5, today.month, today.day);
    final picked = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate: widget.dateOfBirth ?? last,
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (picked != null) widget.onDateChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final age = BirthDataFields.ageOf(widget.dateOfBirth, BirthDataFields._today());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: 'Data de nascimento *',
          controller: _text,
          readOnly: true,
          monoText: true,
          hint: 'dd/mm/aaaa',
          enabled: !widget.disabled,
          onTap: widget.disabled ? null : _pick,
        ),
        const SizedBox(height: AppSpace.x2),
        const FieldLabel('Sexo *'),
        const SizedBox(height: 6),
        Semantics(
          label: 'Sexo',
          child: Wrap(
            spacing: AppSpace.x1,
            children: [
              for (final (value, text) in BirthDataFields.options)
                // `.birth-sex .chip-btn`: 88 de largura mínima (64 + 12 de cada lado).
                ChipButton(
                  selected: widget.sex == value,
                  onPressed: widget.disabled ? null : () => widget.onSexChanged(value),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 64, minHeight: 28),
                    child: Center(widthFactor: 1, child: Text(text, textAlign: TextAlign.center)),
                  ),
                ),
            ],
          ),
        ),
        if (age != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.x1),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '$age', style: mono(context, size: 12.8, color: context.colors.textMuted)),
                const TextSpan(
                    text: ' anos. Usada na avaliação, nas zonas de FC, na comparação com a população e no parabéns.'),
              ]),
              style: TextStyle(color: context.colors.textMuted, fontSize: 12.8),
            ),
          ),
      ],
    );
  }
}
