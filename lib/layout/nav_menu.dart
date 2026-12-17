import 'package:material_ui/material_ui.dart';

import '../auth/auth_state.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';

/// Item do menu: rota, rótulo, ícone de `assets/icons` e contador (solicitações/consultas).
@immutable
class NavItem {
  const NavItem(this.href, this.label, this.icon, {this.badge = 0, this.matchAll = false, this.alsoActiveOn});

  final String href, label, icon;
  final int badge;

  /// `NavLinkMatch.All`: acende só na rota exata (Início, Financeiro do nutricionista).
  final bool matchAll;

  /// Outra rota que também acende o item (o Calendário do aluno acende em /agenda).
  final String? alsoActiveOn;
}

/// Grupo com subitens (decidido no APP em 2026-11-26): abre sozinho quando a tela atual é
/// dele; com um item só, vira link direto.
@immutable
class NavGroup {
  const NavGroup(this.key, this.label, this.icon, this.items, {this.activeRoutes});

  final String key, label, icon;
  final List<NavItem> items;

  /// Rotas que acendem o grupo além dos subitens (o grupo Perfil do personal).
  final List<String>? activeRoutes;
}

/// Contadores vindos da API (`PendingCounts`, provido pelo `MainShell`). Antes de a contagem
/// responder ficam em zero, como no APP.
@immutable
class NavCounters {
  const NavCounters({this.pendingRequests = 0, this.pendingAppointments = 0, this.showMyPersonal = false});

  final int pendingRequests, pendingAppointments;

  /// Nutricionista só vê "Meu personal" com vínculo pendente ou aceito (F2).
  final bool showMyPersonal;
}

/// Monta a lista do menu na ordem do `NavMenu.razor`, papel por papel.
List<Object> buildNavEntries(String? role, NavCounters n) {
  final entries = <Object>[const NavItem('/inicio', 'Início', 'home', matchAll: true)];
  if (role == null) return entries;

  if (role != Roles.personal) entries.add(const NavItem('/perfil', 'Perfil', 'user_circle'));

  final agenda = NavGroup('agenda', 'Agenda', 'clock', [
    NavItem('/agenda', 'Consultas', 'clock', badge: n.pendingAppointments),
    NavItem('/solicitacoes', 'Solicitações', 'bubble_upload', badge: n.pendingRequests),
  ]);

  switch (role) {
    // Aluno, na ordem pedida em 2026-12-15: Início · Perfil · Calendário · Treinos · Minha dieta ·
    // Avaliação física · Profissionais (com Solicitações).
    case Roles.student:
      entries.addAll([
        NavItem('/calendario', 'Calendário', 'clock', badge: n.pendingAppointments, alsoActiveOn: '/agenda'),
        const NavGroup('treinos', 'Treinos', 'task-square', [
          NavItem('/treinos', 'Musculação', 'gym'),
          NavItem('/treinos/endurance', 'Endurance', 'running'),
          NavItem('/conquistas', 'Conquistas', 'activity'),
        ]),
        const NavItem('/dieta', 'Minha dieta', 'clipboard-check'),
        const NavItem('/avaliacao', 'Avaliação física', 'clipboard-check'),
        NavGroup('profissionais', 'Profissionais', 'group', [
          const NavItem('/meu-personal', 'Personal', 'whatsapp'),
          const NavItem('/meu-nutricionista', 'Nutricionista', 'user_square'),
          NavItem('/solicitacoes', 'Solicitações', 'bubble_upload', badge: n.pendingRequests),
          const NavItem('/profissionais/ranking', 'Ranking', 'activity'),
        ]),
      ]);

    case Roles.personal:
      entries.addAll([
        const NavItem('/alunos', 'Meus alunos', 'group'),
        const NavItem('/biblioteca-treinos', 'Biblioteca de treinos', 'task-square'),
        const NavItem('/avaliacao', 'Avaliação física', 'clipboard-check'),
        agenda,
        const NavItem('/financeiro', 'Financeiro', 'credit_card'),
        const NavGroup(
          'perfil',
          'Perfil',
          'user_circle',
          [
            NavItem('/perfil', 'Informações pessoais', 'user'),
            NavItem('/treino-e-dieta', 'Treino e dieta', 'gym'),
          ],
          // O grupo Perfil abre sozinho quando a tela atual é dele.
          activeRoutes: [
            'perfil', 'treino-e-dieta', 'treinos', 'dieta', 'conquistas', 'meu-nutricionista',
            'profissionais', 'historico', 'estatisticas', 'evolucao',
          ],
        ),
      ]);

    case Roles.nutritionist:
      entries.addAll([
        const NavItem('/pacientes', 'Meus pacientes', 'group'),
        const NavItem('/dietas-padrao', 'Biblioteca de dietas', 'clipboard-check'),
        const NavItem('/financeiro', 'Financeiro', 'credit_card', matchAll: true),
        const NavItem('/treinos', 'Meus treinos', 'task-square'),
        if (n.showMyPersonal) const NavItem('/meu-personal', 'Meu personal', 'user_square'),
        const NavItem('/avaliacao', 'Avaliação física', 'clipboard-check'),
        const NavItem('/profissionais', 'Profissionais', 'search'),
        NavItem('/solicitacoes', 'Solicitações', 'bubble_upload', badge: n.pendingRequests),
      ]);

    case Roles.manager:
      entries.add(const NavItem('/avaliacao', 'Avaliação física', 'clipboard-check'));

    case Roles.admin:
      entries.addAll(const [
        NavItem('/admin/users', 'Contas', 'user'),
        NavItem('/admin/planos', 'Planos', 'credit_card'),
        NavItem('/admin/comissao', 'Comissão e repasses', 'settings'),
        NavItem('/admin/exercises', 'Exercícios', 'running'),
        NavItem('/admin/alimentos', 'Alimentos', 'clipboard-check'),
        NavItem('/biblioteca-treinos', 'Biblioteca de treinos', 'task-square'),
        NavItem('/dietas-padrao', 'Biblioteca de dietas', 'clipboard-check'),
        NavItem('/admin/cupons', 'Cupons', 'task-square'),
        NavItem('/admin/playlist', 'Playlist', 'activity'),
        NavItem('/admin/noticias', 'Notícias', 'clipboard-check'),
        NavItem('/admin/avaliacoes-profissionais', 'Avaliações', 'activity'),
        NavItem('/admin/relogios', 'Relógios', 'activity'),
      ]);
  }
  return entries;
}

/// Regra de "aceso" do APP: o NavLink acende por prefixo; nos grupos vale o href mais
/// longo que casa (em /treinos/endurance acende Endurance, não Musculação).
bool isCurrent(String location, NavItem item) {
  final path = location.split(RegExp('[?#]')).first;
  if (item.matchAll) return path == item.href;
  bool under(String href) => path == href || path.startsWith('$href/');
  return under(item.href) || (item.alsoActiveOn != null && under(item.alsoActiveOn!));
}

NavItem? currentItemOf(String location, List<NavItem> items) {
  NavItem? best;
  for (final i in items) {
    if (isCurrent(location, i) && (best == null || i.href.length > best.href.length)) best = i;
  }
  return best;
}

/// Lista do menu aberto (painel abaixo da barra, como o sanfona do celular no APP).
class NavMenuPanel extends StatefulWidget {
  const NavMenuPanel({
    super.key,
    required this.location,
    required this.role,
    required this.counters,
    required this.onNavigate,
    required this.onLogout,
  });

  final String location;
  final String? role;
  final NavCounters counters;
  final ValueChanged<String> onNavigate;
  final VoidCallback onLogout;

  @override
  State<NavMenuPanel> createState() => _NavMenuPanelState();
}

class _NavMenuPanelState extends State<NavMenuPanel> {
  /// Escolha manual de abrir/fechar cada grupo; sem escolha, abre se a tela é dele.
  final Map<String, bool> _groupOpen = {};

  @override
  Widget build(BuildContext context) {
    final entries = buildNavEntries(widget.role, widget.counters);
    final authenticated = widget.role != null;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x2),
      children: [
        for (final e in entries)
          if (e is NavItem) _link(e, sub: false, active: isCurrent(widget.location, e)) else ..._group(e as NavGroup),
        const SizedBox(height: AppSpace.x2),
        if (authenticated)
          _link(const NavItem('/configuracoes', 'Configurações', 'settings'),
              sub: false, active: isCurrent(widget.location, const NavItem('/configuracoes', '', ''))),
        _Row(icon: 'log_out', label: 'Sair', active: false, sub: false, onTap: widget.onLogout),
        const SizedBox(height: 20),
      ],
    );
  }

  List<Widget> _group(NavGroup g) {
    final active = currentItemOf(widget.location, g.items);
    if (g.items.length == 1) return [_link(g.items.first, sub: false, active: active != null)];

    final first = widget.location.split(RegExp('[?#/]')).where((s) => s.isNotEmpty).firstOrNull;
    final current = active != null || (g.activeRoutes?.contains(first) ?? false);
    final open = _groupOpen[g.key] ?? current;
    final badge = g.items.fold(0, (sum, i) => sum + i.badge);

    return [
      _Row(
        icon: g.icon,
        label: g.label,
        active: false,
        current: current,
        sub: false,
        // Fechado, o grupo carrega a soma dos contadores, para o aviso não sumir.
        badge: open ? 0 : badge,
        expanded: open,
        onTap: () => setState(() => _groupOpen[g.key] = !open),
      ),
      AnimatedSize(
        duration: AppMotion.of(context, AppMotion.quick),
        curve: AppMotion.standard,
        alignment: Alignment.topCenter,
        child: open
            ? Column(children: [for (final i in g.items) _link(i, sub: true, active: identical(i, active))])
            : const SizedBox(width: double.infinity),
      ),
    ];
  }

  Widget _link(NavItem item, {required bool sub, required bool active}) => _Row(
        icon: item.icon,
        label: item.label,
        active: active,
        sub: sub,
        badge: item.badge,
        onTap: () => widget.onNavigate(item.href),
      );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.active,
    required this.sub,
    required this.onTap,
    this.badge = 0,
    this.expanded,
    this.current = false,
  });

  final String icon, label;
  final bool active, sub, current;
  final int badge;

  /// Não nulo = é um grupo (mostra a seta e anuncia aberto/fechado).
  final bool? expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = active ? c.onAccent : c.sidebarText;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.x2, 0, AppSpace.x2, AppSpace.x1),
      child: Semantics(
        button: true,
        selected: active,
        expanded: expanded,
        label: badge > 0 ? '$label, $badge' : label,
        excludeSemantics: true,
        child: Material(
          color: active ? c.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            highlightColor: c.surface2,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kMinTouch),
              child: Padding(
                padding: EdgeInsets.fromLTRB(sub ? 40 : AppSpace.x2, 6, AppSpace.x2, 6),
                child: Row(
                  children: [
                    AssetIcon(icon, size: 20, color: fg),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(label,
                          style: TextStyle(color: current ? c.sidebarText : fg, fontSize: 14.4, height: 1.25)),
                    ),
                    if (badge > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(color: c.sidebarText, borderRadius: BorderRadius.circular(AppRadius.md)),
                        child: Text('$badge',
                            style: TextStyle(
                                fontFamily: AppFonts.mono,
                                color: c.sidebarBg,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                height: 1.5)),
                      ),
                    if (expanded != null) ...[
                      const SizedBox(width: AppSpace.x1),
                      AnimatedRotation(
                        turns: expanded! ? 0.5 : 0,
                        duration: AppMotion.of(context, AppMotion.quick),
                        curve: AppMotion.standard,
                        child: Opacity(opacity: 0.6, child: AssetIcon('page-down', size: 16, color: c.sidebarText)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
