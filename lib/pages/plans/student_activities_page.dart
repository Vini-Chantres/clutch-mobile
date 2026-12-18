import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/dashboard_api.dart';
import '../../api/links_api.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/effort_levels.dart';
import '../../training/text_key.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import '../home/home_widgets.dart';
import '../home/trainer_panel.dart' show TrainerPanel;
import '../system_pages.dart';
import 'plans_page.dart' show plansPagePadding;

/// `StudentActivities.razor` (`/atividades`, só personal): o "ver todas" das Últimas atividades
/// do Início (PROMPT 13). Treinos concluídos dos alunos nos últimos 30 dias, filtro por aluno, de
/// 20 em 20.
class StudentActivitiesPage extends StatefulWidget {
  const StudentActivitiesPage({super.key, this.studentId});

  /// `?aluno=`.
  final String? studentId;

  static const pageSize = 20;

  @override
  State<StudentActivitiesPage> createState() => _StudentActivitiesPageState();
}

class _StudentActivitiesPageState extends State<StudentActivitiesPage> {
  late final _api = context.read<ApiClient>();
  List<StudentRosterItem> _students = const [];
  List<StudentActivity>? _items;
  late String _studentId = widget.studentId ?? '';
  int _shown = StudentActivitiesPage.pageSize;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final roster = await DashboardApi(_api).studentRoster();
    if (!mounted) return;
    if (roster.isSuccess) {
      _students = [...roster.value!]..sort((a, b) => TextKey.fold(a.name).compareTo(TextKey.fold(b.name)));
    }
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      _items = null;
      _error = null;
      _shown = StudentActivitiesPage.pageSize;
    });
    final result = await LinksApi(_api).listStudentActivities(studentId: _studentId.isEmpty ? null : _studentId);
    if (!mounted) return;
    setState(() => result.isSuccess ? _items = result.value : _error = result.error);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = _items;
    return ListView(
      padding: plansPagePadding,
      children: [
        const PageTitle('Atividades dos alunos'),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Treinos concluídos nos últimos '),
            monoSpan(context, '30', color: c.textMuted),
            const TextSpan(text: ' dias.'),
          ]),
          style: muted(context),
        ),
        const SizedBox(height: AppSpace.x2),
        AppSelect<String>(
          label: 'Aluno',
          value: _studentId,
          options: [('', 'Todos os alunos'), for (final s in _students) (s.studentId, s.name)],
          onChanged: (v) {
            _studentId = v;
            _load();
          },
        ),
        const SizedBox(height: AppSpace.x2),
        if (_error != null)
          AlertBox(_error!)
        else if (items == null)
          const Skeleton.cards()
        else if (items.isEmpty)
          const AppCard(
            outlined: true,
            child: EmptyState(
                compact: true, iconName: 'activity', description: 'Nenhum treino concluído nos últimos 30 dias.'),
          )
        else
          HomeCard(children: [
            for (final (i, item) in items.take(_shown).indexed) StudentActivityCard(item, first: i == 0),
            if (items.length > _shown) ...[
              const SizedBox(height: AppSpace.x2),
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  label: 'Mostrar mais ${(items.length - _shown).clamp(0, StudentActivitiesPage.pageSize)}',
                  onPressed: () => setState(() => _shown += StudentActivitiesPage.pageSize),
                ),
              ),
            ],
          ]),
      ],
    );
  }
}

/// `StudentActivityCard.razor`: um treino concluído de aluno com o detalhe (exercícios, séries,
/// volume, PSE, recordes e o recado). Mora em "Atividades dos alunos"; o Início mostra só a linha.
class StudentActivityCard extends StatelessWidget {
  const StudentActivityCard(this.item, {super.key, this.first = false, this.now});

  final StudentActivity item;
  final bool first;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      link: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.go('/alunos/${item.studentId}/historico'),
        child: Container(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
          decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: Text(item.studentName, style: TextStyle(fontWeight: FontWeight.w700, color: c.text))),
                  const SizedBox(width: AppSpace.x1),
                  Text(TrainerPanel.ago(item.endedAt, now ?? DateTime.now()),
                      style: mono(context, size: 12, color: c.textMuted)),
                ],
              ),
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${item.routineName} · '),
                  monoSpan(context, '${item.exercises}', color: c.textMuted),
                  TextSpan(text: item.exercises == 1 ? ' exercício · ' : ' exercícios · '),
                  monoSpan(context, '${item.sets}', color: c.textMuted),
                  TextSpan(text: item.sets == 1 ? ' série' : ' séries'),
                ]),
                style: muted(context),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: AppSpace.x2,
                runSpacing: 4,
                children: [
                  if (item.volume > 0)
                    Text.rich(TextSpan(children: [
                      monoSpan(context, fmtNum(item.volume, decimals: 0, group: true), weight: FontWeight.w700),
                      unitSpan(context, 'kg', 14),
                      TextSpan(text: ' volume', style: muted(context, 12.8)),
                    ])),
                  if (item.perceivedEffort != null)
                    Text.rich(TextSpan(children: [
                      TextSpan(text: 'PSE ', style: muted(context, 12.8)),
                      monoSpan(context, '${item.perceivedEffort}', weight: FontWeight.w700),
                      TextSpan(text: ' · ${EffortLevels.name(item.perceivedEffort!)}', style: muted(context, 12.8)),
                    ])),
                  if (item.records.isNotEmpty)
                    Text.rich(
                      TextSpan(children: [
                        monoSpan(context, '${item.records.length}', color: c.accent, weight: FontWeight.w700),
                        TextSpan(text: item.records.length == 1 ? ' recorde' : ' recordes'),
                      ]),
                      style: TextStyle(color: c.accent, fontWeight: FontWeight.w700),
                    ),
                ],
              ),
              if (item.records.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(item.records.join(' · '), style: muted(context, 12.8)),
              ],
              if ((item.observation ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('“${item.observation}”', style: muted(context, 12.8).copyWith(fontStyle: FontStyle.italic)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
