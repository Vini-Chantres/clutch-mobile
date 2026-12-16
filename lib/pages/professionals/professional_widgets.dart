import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';

/// Nota no formato `0.0` do pt-BR (`4,5`).
String formatRating(double rating) => rating.toStringAsFixed(1).replaceAll('.', ',');

/// Posição no ranking: vale para a lista inteira, então soma as páginas anteriores.
int rankPosition(int page, int pageSize, int index) => (page - 1) * pageSize + index + 1;

/// `.icon-btn`: só o ícone, alvo de 48. `pressed` = filtro aplicado (terracota com linha).
class IconBtn extends StatelessWidget {
  const IconBtn({super.key, required this.icon, required this.label, required this.onTap, this.pressed});

  final String icon, label;
  final VoidCallback onTap;
  final bool? pressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final on = pressed == true;
    return Semantics(
      button: true,
      label: label,
      toggled: pressed,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.quick),
            constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(color: on ? c.accent : Colors.transparent),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: AppIcon(icon, size: 24, color: on ? c.accent : c.textMuted),
          ),
        ),
      ),
    );
  }
}

/// `.trainer-avatar`: 64 × 64, recorte quadrado (só a foto da tela de Perfil é redonda).
class ProfessionalAvatar extends StatelessWidget {
  const ProfessionalAvatar({super.key, required this.url, required this.name});

  final String? url;
  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final empty = Container(
      width: 64,
      height: 64,
      color: c.surface2,
      alignment: Alignment.center,
      child: AppIcon('user-circle', size: 28, color: c.textMuted),
    );
    if (url == null) return empty;
    return Semantics(
      image: true,
      label: 'Foto de $name',
      child: Image.network(url!, width: 64, height: 64, fit: BoxFit.cover, errorBuilder: (_, _, _) => empty),
    );
  }
}

/// `.catalog-pager` com o texto da lista (`Próximos`/`Próximas`).
class CatalogPager extends StatelessWidget {
  const CatalogPager({
    super.key,
    required this.page,
    required this.totalPages,
    required this.onPage,
    required this.label,
    required this.nextLabel,
    this.busy = false,
  });

  final int page, totalPages;
  final ValueChanged<int> onPage;
  final String label, nextLabel;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    if (totalPages <= 1) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.x3),
      child: Semantics(
        container: true,
        label: label,
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            ChipButton(onPressed: busy || page <= 1 ? null : () => onPage(page - 1), child: const Text('← Anteriores')),
            Text('$page / $totalPages', style: mono(context)),
            ChipButton(
                onPressed: busy || page >= totalPages ? null : () => onPage(page + 1), child: Text('$nextLabel →')),
          ],
        ),
      ),
    );
  }
}

/// Erro com "Tentar novamente" dentro do bloco, como no APP.
class RetryError extends StatelessWidget {
  const RetryError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.x2),
        decoration: BoxDecoration(
          color: c.dangerBg,
          border: Border.all(color: c.dangerText),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.x1,
          children: [
            Text(message, style: TextStyle(color: c.dangerText, fontSize: 14.4)),
            ChipButton(onPressed: onRetry, child: const Text('Tentar novamente')),
          ],
        ),
      ),
    );
  }
}

/// `h2` dos cards e seções.
TextStyle h2Style(BuildContext context) =>
    TextStyle(color: context.colors.text, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.2);
