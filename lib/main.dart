import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api/api_client.dart';
import 'api/billing_api.dart';
import 'api/notifications_api.dart';
import 'app/env.dart';
import 'auth/auth_api.dart';
import 'auth/auth_state.dart';
import 'auth/session_store.dart';
import 'billing/store.dart';
import 'routing/router.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'training/active_workout_state.dart';
import 'training/rest_notifier_native.dart';
import 'training/workout_draft.dart';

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

  // Aviso do fim do descanso com a tela bloqueada (MauiRestNotifier).
  final restNotifier = NativeRestNotifier();
  await restNotifier.init();

  runApp(ClutchApp(
    auth: auth,
    theme: ThemeController(prefs),
    authApi: authApi,
    api: api,
    billing: billing,
    workout: ActiveWorkoutState(PreferencesWorkoutDraftStore(prefs)),
    restNotifier: restNotifier,
    store: DeviceStore(),
  ));
}

class ClutchApp extends StatefulWidget {
  const ClutchApp({
    super.key,
    required this.auth,
    required this.theme,
    required this.authApi,
    required this.api,
    required this.billing,
    this.workout,
    this.restNotifier = const NoRestNotifier(),
    this.haptics = const DeviceHapticAlert(),
    this.store,
  });

  final AuthState auth;
  final ThemeController theme;
  final AuthApi authApi;
  final ApiClient api;
  final BillingGate billing;

  /// Treino em andamento. Nulo (testes) = rascunho só em memória.
  final ActiveWorkoutState? workout;

  /// Aviso nativo do fim do descanso e a vibração do alerta (`IRestNotifier`/`IHapticAlert`).
  final RestNotifier restNotifier;
  final HapticAlert haptics;

  /// Google Play ou App Store. Nulo (testes) = sem compra no app.
  final Store? store;

  @override
  State<ClutchApp> createState() => _ClutchAppState();
}

class _ClutchAppState extends State<ClutchApp> {
  late final GoRouter _router = buildRouter(widget.auth);
  late final ActiveWorkoutState _workout = widget.workout ?? ActiveWorkoutState(MemoryWorkoutDraftStore());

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
        ChangeNotifierProvider.value(value: _workout),
        // Já na abertura: uma compra confirmada com o app fechado chega assim que ele abre.
        ChangeNotifierProvider(lazy: false, create: (_) => StorePurchases(BillingApi(widget.api), widget.store)),
        Provider<RestNotifier>.value(value: widget.restNotifier),
        Provider<HapticAlert>.value(value: widget.haptics),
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
