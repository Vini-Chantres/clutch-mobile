import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api/api_client.dart';
import 'api/notifications_api.dart';
import 'app/env.dart';
import 'auth/auth_api.dart';
import 'auth/auth_state.dart';
import 'auth/session_store.dart';
import 'routing/router.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final baseUrl = Env.apiBaseUrl; // Falha cedo com endereço inválido, como o MauiProgram.
  final prefs = await SharedPreferences.getInstance();

  final authApi = AuthApi(baseUrl);
  // Reidrata a sessão ANTES de montar as rotas, para a guarda não derrubar quem já está logado.
  final auth = AuthState(SecureSessionStore(), authApi);
  await auth.initialize();
  final billing = BillingGate();
  final api = ApiClient(
    baseUrl: baseUrl,
    auth: auth,
    authApi: authApi,
    language: ExerciseLanguage(prefs),
    billing: billing,
  );

  runApp(ClutchApp(auth: auth, theme: ThemeController(prefs), authApi: authApi, api: api, billing: billing));
}

class ClutchApp extends StatefulWidget {
  const ClutchApp({
    super.key,
    required this.auth,
    required this.theme,
    required this.authApi,
    required this.api,
    required this.billing,
  });

  final AuthState auth;
  final ThemeController theme;
  final AuthApi authApi;
  final ApiClient api;
  final BillingGate billing;

  @override
  State<ClutchApp> createState() => _ClutchAppState();
}

class _ClutchAppState extends State<ClutchApp> {
  late final GoRouter _router = buildRouter(widget.auth);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.auth),
        ChangeNotifierProvider.value(value: widget.theme),
        Provider.value(value: widget.authApi),
        Provider.value(value: widget.api),
        Provider.value(value: widget.billing),
        ChangeNotifierProvider(create: (_) => NotificationState()),
      ],
      child: Consumer<ThemeController>(
        builder: (context, theme, _) => AnnotatedRegion<SystemUiOverlayStyle>(
          // A faixa do topo é sempre ferro: ícones da barra de status claros nos dois temas.
          value: SystemUiOverlayStyle.light,
          child: MaterialApp.router(
            title: 'CLUTCH',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: theme.mode,
            routerConfig: _router,
            locale: const Locale('pt', 'BR'),
            supportedLocales: const [Locale('pt', 'BR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
          ),
        ),
      ),
    );
  }
}
