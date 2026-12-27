import 'package:material_ui/material_ui.dart';

/// Layout de cada página, como o `@layout` do APP (sem `@layout` = `MainLayout`).
enum PageLayout { main, auth, legal }

/// Uma página do APP: as rotas dela, quem pode abrir e em que fase da migração ela chega.
@immutable
class AppPage {
  const AppPage(this.title, this.paths, {this.roles = const [], this.anonymous = false, this.layout = PageLayout.main, required this.phase});

  final String title;

  /// Mesmos caminhos do `@page`, com `{Id:guid}` virando `:id`.
  final List<String> paths;

  /// `[Authorize(Roles = "...")]`. Vazio com `anonymous: false` = `[Authorize]` (qualquer logado).
  final List<String> roles;

  /// Sem `[Authorize]`: abre sem login (login, cadastro, termos...).
  final bool anonymous;
  final PageLayout layout;

  /// Fase do PLANO-MIGRACAO.md em que a tela é portada.
  final int phase;

  bool allows(String? role) {
    if (anonymous) return true;
    if (role == null) return false;
    return roles.isEmpty || roles.contains(role);
  }
}

const _s = 'student', _p = 'personal', _n = 'nutritionist', _m = 'manager', _a = 'admin';

/// Gestão de academias está desligada no APP: `Roles = "__gyms_disabled__"` não casa com
/// papel nenhum, então ninguém abre. Replicado igual.
const _gymsDisabled = '__gyms_disabled__';

/// Todas as 68 páginas do `SistemaPersonal.Shared/Pages` (APP `origin/dev` @ efb806a, mais o
/// `EnduranceRun` que entrou no `9f5055e`).
/// A ordem importa onde um caminho fixo divide prefixo com um parâmetro
/// (`/endurance/biblioteca/novo` antes de `/endurance/biblioteca/:templateId`).
const List<AppPage> kPages = [
  // F1 — autenticação e documentos
  AppPage('Entrar', ['/login'], anonymous: true, layout: PageLayout.auth, phase: 1),
  AppPage('Criar conta', ['/register'], anonymous: true, layout: PageLayout.auth, phase: 1),
  AppPage('Esqueci minha senha', ['/esqueci-minha-senha'], anonymous: true, layout: PageLayout.auth, phase: 1),
  AppPage('Nova senha', ['/reset-password'], anonymous: true, layout: PageLayout.auth, phase: 1),
  AppPage('Confirmar e-mail', ['/verify-email'], anonymous: true, layout: PageLayout.auth, phase: 1),
  AppPage('Convite', ['/c/:code'], anonymous: true, layout: PageLayout.auth, phase: 1),
  // Login social é indisponível no app nativo (igual ao MAUI); a rota existe e não é usada.
  AppPage('Entrando', ['/auth/external-callback'], anonymous: true, layout: PageLayout.auth, phase: 1),
  AppPage('Termos de Uso', ['/termos'], anonymous: true, layout: PageLayout.legal, phase: 1),
  AppPage('Privacidade', ['/privacidade'], anonymous: true, layout: PageLayout.legal, phase: 1),
  AppPage('Excluir conta', ['/excluir-conta'], anonymous: true, layout: PageLayout.legal, phase: 1),

  // F2 — início, perfil, vínculos, notícias
  AppPage('Início', ['/inicio'], phase: 2),
  AppPage('Perfil', ['/perfil'], phase: 2),
  AppPage('Configurações', ['/configuracoes'], phase: 2),
  AppPage('Relógios', ['/configuracoes/relogios'], roles: [_s, _p], phase: 7),
  AppPage('Notificações', ['/notificacoes'], phase: 2),
  AppPage('Vínculos', ['/vinculos'], roles: [_s, _p, _n], phase: 2),
  AppPage('Meu personal', ['/meu-personal'], roles: [_s, _n], phase: 2),
  AppPage('Meu nutricionista', ['/meu-nutricionista'], roles: [_s, _p], phase: 2),
  AppPage('Treino e dieta', ['/treino-e-dieta'], roles: [_p], phase: 2),
  AppPage('Academias', ['/academias'], roles: [_gymsDisabled], phase: 2),
  AppPage('Gestão', ['/gestao'], roles: [_gymsDisabled], phase: 2),
  AppPage('Meus pacientes', ['/pacientes'], roles: [_n], phase: 2),
  AppPage('Profissionais', ['/profissionais', '/profissionais/ranking'], roles: [_s, _p, _n], phase: 2),
  AppPage('Avaliações do profissional', ['/profissionais/:professionalId/avaliacoes'], roles: [_s, _p, _n], phase: 2),
  AppPage('Notícias', ['/noticias'], phase: 2),
  AppPage('Notícia', ['/noticias/:id'], phase: 2),

  // F3 — treino
  AppPage('Treinos', ['/treinos', '/treinos/endurance', '/treinos/endurance/:enduranceTab'], roles: [_s, _p, _n], phase: 3),
  AppPage('Plano de treino', ['/treinos/:planId'], roles: [_s, _p, _n, _a], phase: 3),
  AppPage('Treinar', ['/treinar/:routineId'], roles: [_s, _p, _n], phase: 3),
  AppPage('Histórico', ['/historico', '/pacientes/:ownerId/historico', '/alunos/:ownerId/historico'], roles: [_s, _p, _n], phase: 3),
  AppPage('Estatísticas', ['/estatisticas', '/alunos/:studentId/estatisticas'], roles: [_s, _p], phase: 3),
  AppPage('Evolução', ['/evolucao'], roles: [_s, _p, _n], phase: 3),
  AppPage('Evolução por treino', ['/evolucao/treinos', '/alunos/:studentId/evolucao/treinos', '/pacientes/:studentId/evolucao/treinos'], roles: [_s, _p, _n], phase: 3),
  AppPage('Evolução do aluno', ['/alunos/:studentId/evolucao'], roles: [_p], phase: 3),
  AppPage('Conquistas', ['/conquistas'], roles: [_s, _p], phase: 3),
  AppPage('Biblioteca de treinos', ['/biblioteca-treinos', '/biblioteca-treinos/endurance'], roles: [_p, _a], phase: 3),
  AppPage('Treinos padrão', ['/treinos-padrao'], roles: [_p, _a], phase: 3),
  AppPage('Meus alunos', ['/alunos'], roles: [_p], phase: 3),
  AppPage('Atividades dos alunos', ['/atividades'], roles: [_p], phase: 3),
  AppPage('Treinos do aluno', ['/alunos/:studentId/treinos', '/pacientes/:studentId/treinos'], roles: [_p, _n], phase: 3),
  AppPage('Temporada', ['/temporada', '/alunos/:studentId/temporada', '/pacientes/:studentId/temporada'], roles: [_s, _p, _n, _m], phase: 3),

  // F4 — dieta
  AppPage('Dieta', ['/dieta', '/alunos/:ownerId/dieta', '/pacientes/:ownerId/dieta', '/admin/users/:ownerId/dieta'], roles: [_s, _p, _n, _a], phase: 4),
  AppPage('Biblioteca de dietas', ['/dietas-padrao'], roles: [_a, _n], phase: 4),

  // F5 — avaliação
  AppPage('Avaliação física', ['/avaliacao', '/alunos/:studentId/avaliacao', '/pacientes/:studentId/avaliacao'], phase: 5),
  AppPage('Avaliação presencial', ['/avaliacao/presencial', '/alunos/:studentId/avaliacao/presencial', '/pacientes/:studentId/avaliacao/presencial'], roles: [_p, _n, _m, _a], phase: 5),
  AppPage('Apresentação da avaliação', ['/avaliacao/:id/apresentacao', '/alunos/:studentId/avaliacao/:id/apresentacao', '/pacientes/:studentId/avaliacao/:id/apresentacao'], phase: 5),
  AppPage('Autoavaliação', ['/autoavaliacao'], roles: [_s, _p, _a], phase: 5),

  // F6 — agenda e solicitações
  AppPage('Agenda', ['/agenda', '/calendario'], roles: [_s, _p], phase: 6),
  AppPage('Solicitações', ['/solicitacoes'], roles: [_s, _p, _n], phase: 6),

  // F7 — endurance e plano com IA
  AppPage('Endurance', ['/endurance', '/endurance/:tab'], roles: [_s, _p], phase: 7),
  AppPage('Atividade', ['/endurance/atividades/:id'], roles: [_s, _p, _n, _m], phase: 7),
  AppPage('Treino de endurance', ['/endurance/treino/novo', '/endurance/treino/:id', '/endurance/biblioteca/novo', '/endurance/biblioteca/:templateId'], roles: [_s, _p], phase: 7),
  AppPage('Executar treino', ['/endurance/executar/:id'], roles: [_s, _p], phase: 7),
  AppPage('Plano com IA', ['/plano-ia'], roles: [_s], phase: 7),

  // F8 — assinatura e financeiro
  AppPage('Planos', ['/planos'], roles: [_s, _p, _n], phase: 8),
  AppPage('Assinatura', ['/assinatura'], roles: [_s, _p, _n], phase: 8),
  AppPage('Retorno do pagamento', ['/assinatura/retorno'], roles: [_s, _p, _n], phase: 8),
  AppPage('Financeiro', ['/financeiro'], roles: [_p, _n], phase: 8),
  AppPage('Meu financeiro', ['/financeiro/meu'], phase: 8),

  // F9 — admin
  AppPage('Contas', ['/admin/users'], roles: [_a], phase: 9),
  AppPage('Conta', ['/admin/users/:id'], roles: [_a], phase: 9),
  AppPage('Exercícios', ['/admin/exercises'], roles: [_a], phase: 9),
  AppPage('Alimentos', ['/admin/alimentos'], roles: [_a], phase: 9),
  AppPage('Academias (admin)', ['/admin/gyms'], roles: [_gymsDisabled], phase: 9),
  AppPage('Lojas', ['/admin/lojas'], roles: [_a], phase: 9),
  AppPage('Planos (admin)', ['/admin/planos'], roles: [_a], phase: 9),
  AppPage('Cupons', ['/admin/cupons'], roles: [_a], phase: 9),
  AppPage('Fontes de notícias', ['/admin/noticias'], roles: [_a], phase: 9),
  AppPage('Playlist', ['/admin/playlist'], roles: [_a], phase: 9),
  AppPage('Avaliações de profissionais', ['/admin/avaliacoes-profissionais'], roles: [_a], phase: 9),
  AppPage('Relógios', ['/admin/relogios'], roles: [_a], phase: 9),
  AppPage('Comissão e repasses', ['/admin/comissao'], roles: [_a], phase: 9),
];
