import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/surfaces.dart';
import 'contact_pages.dart';
import 'link_widgets.dart';
import 'patients_page.dart';

/// Telas da F2 desta pasta, pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> linksScreens = {
  '/vinculos': (_) => const MyLinksPage(),
  '/meu-personal': (_) => const TrainerContactPage(),
  '/meu-nutricionista': (_) => const NutritionistContactPage(),
  '/pacientes': (_) => const PatientsPage(),
  '/treino-e-dieta': (_) => const TrainingAndDietPage(),
};

/// `MyLinks.razor`: só redireciona para a tela de vínculos do papel.
class MyLinksPage extends StatefulWidget {
  const MyLinksPage({super.key});

  static String targetFor(String? role) => switch (role) {
        Roles.nutritionist => '/pacientes',
        Roles.personal => '/alunos',
        _ => '/meu-personal',
      };

  @override
  State<MyLinksPage> createState() => _MyLinksPageState();
}

class _MyLinksPageState extends State<MyLinksPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go(MyLinksPage.targetFor(context.read<AuthState>().currentUser?.role));
    });
  }

  @override
  Widget build(BuildContext context) => LinksPage(
      children: [Semantics(liveRegion: true, child: MutedText('Redirecionando para seus vínculos…'))]);
}

/// `TrainingAndDiet.razor`: Perfil ▸ Treino e dieta, o lado "aluno" do próprio personal.
class TrainingAndDietPage extends StatelessWidget {
  const TrainingAndDietPage({super.key});

  static const _links = [
    ('/treinos', 'Meus treinos', 'Seus planos, semana, próximo treino e conquistas recentes'),
    ('/dieta', 'Minha dieta', 'Sua dieta e as refeições registradas'),
    ('/conquistas', 'Minhas conquistas', 'Todas as conquistas do seu treino'),
    ('/meu-nutricionista', 'Meu nutricionista', 'Quem acompanha a sua dieta'),
    ('/profissionais', 'Profissionais', 'Encontre um nutricionista ou outro profissional'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return LinksPage(children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ...pageHeader('Treino e dieta', null, null),
        const SizedBox(height: 4),
        const MutedText('Seu próprio treino, sua dieta e quem acompanha você.'),
      ]),
      // `.home-card` + `.home-feed`: linhas separadas por 1 px.
      AppCard(
        outlined: true,
        padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x1, AppSpace.x3, AppSpace.x1),
        child: Column(children: [
          for (final (i, (href, title, detail)) in _links.indexed)
            Container(
              decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.border))),
              child: Semantics(
                link: true,
                child: InkWell(
                  onTap: () => context.go(href),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: kMinTouch, minWidth: double.infinity),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                        const SizedBox(height: 4),
                        MutedText(detail, size: 13.6),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    ]);
  }
}
