import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'buttons.dart';

/// `Pager`: anterior / página / próxima para listas paginadas na API. Some com uma página só.
class Pager extends StatelessWidget {
  const Pager({
    super.key,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.onPage,
    this.label = 'Páginas',
  });

  final int page, pageSize, total;
  final ValueChanged<int> onPage;
  final String label;

  static int totalPages(int total, int pageSize) =>
      total <= 0 || pageSize <= 0 ? 1 : (total / pageSize).ceil();

  @override
  Widget build(BuildContext context) {
    final pages = totalPages(total, pageSize);
    if (pages <= 1) return const SizedBox.shrink();
    return Semantics(
      container: true,
      label: label,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ChipButton(onPressed: page <= 1 ? null : () => onPage(page - 1), child: const Text('← Anteriores')),
          const SizedBox(width: AppSpace.x2),
          Text('$page / $pages', style: mono(context, color: context.colors.text)),
          const SizedBox(width: AppSpace.x2),
          ChipButton(onPressed: page >= pages ? null : () => onPage(page + 1), child: const Text('Próximos →')),
        ],
      ),
    );
  }
}
