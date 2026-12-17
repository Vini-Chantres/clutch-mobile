import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../auth/auth_state.dart';
import '../pages/auth/register_page.dart' show ConsentBox;
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/surfaces.dart';

/// `TermsAcceptanceGate`: conta antiga, aluno cadastrado pelo profissional ou texto novo
/// dos Termos. Sem o aceite não há prova do consentimento, então o app não segue. Não
/// fecha tocando fora nem com o voltar; a única outra saída é sair da conta.
class TermsGate extends StatefulWidget {
  const TermsGate({super.key});

  @override
  State<TermsGate> createState() => _TermsGateState();
}

class _TermsGateState extends State<TermsGate> {
  bool _accepted = false, _busy = false;
  String? _error;

  Future<void> _accept() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await context.read<ApiClient>().call(
          'POST',
          'api/auth/me/accept-terms',
          body: const <String, Object>{},
          parse: (d) => AuthUser.fromJson(d as Map<String, dynamic>),
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.isSuccess && result.value != null) {
      await context.read<AuthState>().updateUser(result.value!);
    } else {
      setState(() => _error = result.error);
    }
  }

  Future<void> _logout() async {
    final auth = context.read<AuthState>();
    await auth.logout();
    if (mounted && !auth.isAuthenticated) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return PopScope(
      canPop: false,
      child: ColoredBox(
        // `.modal-backdrop` pinta o fundo da página por inteiro.
        color: c.bg,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpace.x2),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 416),
                child: Semantics(
                  scopesRoute: true,
                  namesRoute: true,
                  explicitChildNodes: true,
                  label: 'Atualizamos nossos termos',
                  child: AppCard(
                    padding: const EdgeInsets.all(AppSpace.x3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Atualizamos nossos termos',
                            style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w800)),
                        const SizedBox(height: AppSpace.x1),
                        Text(
                          'Para continuar usando o CLUTCH, leia e aceite os Termos de Uso e a Política de Privacidade.',
                          style: TextStyle(color: c.textMuted, fontSize: 14.4),
                        ),
                        const SizedBox(height: AppSpace.x2),
                        ConsentBox(value: _accepted, onChanged: _busy ? null : (v) => setState(() => _accepted = v)),
                        if (_error != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_error!)],
                        const SizedBox(height: AppSpace.x3),
                        AppButton.primary(
                          label: _busy ? 'Salvando...' : 'Aceitar e continuar',
                          expand: true,
                          onPressed: !_accepted || _busy ? null : _accept,
                        ),
                        const SizedBox(height: AppSpace.x1),
                        Center(
                          child: ChipButton(onPressed: _busy ? null : _logout, child: const Text('Sair da conta')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
