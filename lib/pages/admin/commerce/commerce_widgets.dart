import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/format.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/form.dart';
import '../../../widgets/surfaces.dart';
import '../../profile/profile_widgets.dart' show SectionTitle;

/// Corpo das telas do admin: título e conteúdo rolando, com o respiro das demais telas.
Widget adminList(List<Widget> children) => ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: children,
    );

/// Espaço de 16 entre os blocos da tela.
List<Widget> gapped(List<Widget> blocks) => [
      for (final (i, b) in blocks.indexed) ...[if (i > 0) const SizedBox(height: AppSpace.x2), b],
    ];

/// Imagem escolhida para enviar (o original: o servidor valida, reduz e recodifica).
typedef PickedImage = ({Uint8List bytes, String contentType, String fileName});

/// Abre a galeria. Trocável nos testes.
typedef ImagePick = Future<PickedImage?> Function();

const int kMaxUploadBytes = 10 * 1024 * 1024;

Future<PickedImage?> pickGalleryImage() async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null) return null;
  return (bytes: await file.readAsBytes(), contentType: file.mimeType ?? 'image/jpeg', fileName: file.name);
}

/// `.store-logo`: miniatura 48×48 da imagem (URL assinada) ou "—".
class AdminThumb extends StatelessWidget {
  const AdminThumb({super.key, required this.url, required this.alt});

  final String? url;
  final String alt;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dash = Center(child: Text('—', style: mono(context, color: c.textMuted)));
    return Container(
      width: 48,
      height: 48,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: url == null
          ? dash
          : Image.network(url!, fit: BoxFit.contain, semanticLabel: alt, errorBuilder: (_, _, _) => dash),
    );
  }
}

/// Linha da `.admin-table` virada cartão no celular: miniatura, título, fatos e ações.
class AdminItemCard extends StatelessWidget {
  const AdminItemCard({super.key, this.leading, required this.title, required this.facts, required this.actions});

  final Widget? leading;
  final String title;

  /// Rótulo e valor (o valor já vem com a fonte certa).
  final List<(String, Widget)> facts;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(child: SectionTitle(title)),
          ]),
          for (final (label, value) in facts)
            Row(children: [
              Expanded(child: Text(label, style: TextStyle(color: c.textMuted, fontSize: 14))),
              DefaultTextStyle.merge(style: TextStyle(color: c.text, fontSize: 14), child: value),
            ]),
          Wrap(spacing: AppSpace.x1, children: actions),
        ],
      ),
    );
  }
}

/// `<InputDate>` que aceita ficar em branco: toque abre o calendário, o X limpa.
class OptionalDateField extends StatelessWidget {
  const OptionalDateField({super.key, required this.label, required this.value, required this.onChanged, this.enabled = true});

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final picked = await showDatePicker(
        context: context, initialDate: value ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (picked != null) onChanged(DateTime(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(label),
        const SizedBox(height: 6),
        Container(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          decoration: BoxDecoration(
            color: enabled ? c.fieldBg : c.surface2,
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Row(children: [
            Expanded(
              child: Semantics(
                button: true,
                label: label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: enabled ? () => _pick(context) : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    child: Text(value == null ? 'dd/mm/aaaa' : fmtDate(value!),
                        style: mono(context, size: 16, color: value == null || !enabled ? c.textMuted : c.text)),
                  ),
                ),
              ),
            ),
            if (value != null && enabled)
              IconButton(
                tooltip: 'Limpar $label',
                onPressed: () => onChanged(null),
                icon: AppIcon('xmark', size: 18, color: c.textMuted),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: AppIcon('calendar', size: 18, color: c.textMuted),
              ),
          ]),
        ),
      ],
    );
  }
}
