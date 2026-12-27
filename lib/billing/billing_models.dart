import '../app/format.dart';

// `BillingModels.cs`: planos, assinatura, checkout e o painel do admin (F9 reusa).


int? _intOrNull(Object? v) => (v as num?)?.toInt();
List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) f) => [for (final x in (v as List? ?? const [])) f(x as Map<String, dynamic>)];

class BillingPlanPrice {
  const BillingPlanPrice(this.cycle, this.months, this.discountPercent, this.totalPriceCents, {this.compareAtCents});

  factory BillingPlanPrice.fromJson(Map<String, dynamic> j) => BillingPlanPrice(j['cycle'] as String, (j['months'] as num).toInt(),
      (j['discountPercent'] as num).toInt(), (j['totalPriceCents'] as num).toInt(),
      compareAtCents: _intOrNull(j['compareAtCents']));

  final String cycle;
  final int months, discountPercent, totalPriceCents;

  /// Preço "de", riscado: treino e dieta assinados separados.
  final int? compareAtCents;
}

class BillingPlan {
  const BillingPlan({
    required this.code,
    required this.name,
    this.description = '',
    this.isFree = false,
    this.maxClients,
    this.maxWorkoutRoutines,
    this.maxDiets,
    this.includesAiWorkout = false,
    this.includesAiDiet = false,
    this.trialDays = 0,
    this.prices = const [],
  });

  factory BillingPlan.fromJson(Map<String, dynamic> j) => BillingPlan(
        code: j['code'] as String,
        name: j['name'] as String,
        description: j['description'] as String? ?? '',
        isFree: j['isFree'] as bool? ?? false,
        maxClients: _intOrNull(j['maxClients']),
        maxWorkoutRoutines: _intOrNull(j['maxWorkoutRoutines']),
        maxDiets: _intOrNull(j['maxDiets']),
        includesAiWorkout: j['includesAiWorkout'] as bool? ?? false,
        includesAiDiet: j['includesAiDiet'] as bool? ?? false,
        trialDays: _intOrNull(j['trialDays']) ?? 0,
        prices: _list(j['prices'], BillingPlanPrice.fromJson),
      );

  final String code, name, description;
  final bool isFree, includesAiWorkout, includesAiDiet;
  final int? maxClients, maxWorkoutRoutines, maxDiets;
  final int trialDays;
  final List<BillingPlanPrice> prices;

  /// O preço do ciclo, ou o primeiro (`?? Plan.Prices[0]` do `BillingPlanCard`).
  BillingPlanPrice? priceFor(String cycle) {
    for (final p in prices) {
      if (p.cycle == cycle) return p;
    }
    return prices.isEmpty ? null : prices.first;
  }
}

/// Catálogo da página de preços do site, aberto antes do login.
class PublicBillingPlans {
  PublicBillingPlans.fromJson(Map<String, dynamic> j)
      : student = _list(j['student'], BillingPlan.fromJson),
        professional = _list(j['professional'], BillingPlan.fromJson);

  final List<BillingPlan> student, professional;
}

class SubscriptionDetails {
  const SubscriptionDetails({
    required this.id,
    required this.planCode,
    required this.planName,
    required this.cycle,
    required this.method,
    required this.status,
    required this.amountCents,
    this.paidThrough,
    this.trialEndsAt,
    this.canceledAt,
  });

  factory SubscriptionDetails.fromJson(Map<String, dynamic> j) => SubscriptionDetails(
        id: j['id'] as String,
        planCode: j['planCode'] as String,
        planName: j['planName'] as String,
        cycle: j['cycle'] as String,
        method: j['method'] as String,
        status: j['status'] as String,
        amountCents: (j['amountCents'] as num).toInt(),
        paidThrough: parseInstantOrNull(j['paidThrough']),
        trialEndsAt: parseInstantOrNull(j['trialEndsAt']),
        canceledAt: parseInstantOrNull(j['canceledAt']),
      );

  final String id, planCode, planName, cycle, method, status;
  final int amountCents;
  final DateTime? paidThrough, trialEndsAt, canceledAt;
}

/// Upgrade no PIX aguardando o PIX da diferença proporcional. O QR só vem na resposta do
/// próprio upgrade; pedir o upgrade de novo gera outro.
class PendingUpgrade {
  const PendingUpgrade(this.planCode, this.planName, this.amountCents, this.pixExpiresAt,
      {this.pixCode, this.pixQrCodeBase64});

  factory PendingUpgrade.fromJson(Map<String, dynamic> j) => PendingUpgrade(j['planCode'] as String, j['planName'] as String,
      (j['amountCents'] as num).toInt(), parseInstantOrNull(j['pixExpiresAt']),
      pixCode: j['pixCode'] as String?, pixQrCodeBase64: j['pixQrCodeBase64'] as String?);

  final String planCode, planName;
  final int amountCents;
  final DateTime? pixExpiresAt;
  final String? pixCode, pixQrCodeBase64;
}

/// Plano em vigor (gratuito para quem não assina) e o que está em andamento.
class SubscriptionStatus {
  const SubscriptionStatus({
    this.planCode,
    this.planName,
    this.hasAccess = false,
    this.trialAvailable = false,
    this.subscription,
    this.pending,
    this.lifetime = false,
    this.grantEndsAt,
    this.pendingUpgrade,
    this.clientsOverFreePlan,
  });

  factory SubscriptionStatus.fromJson(Map<String, dynamic> j) => SubscriptionStatus(
        planCode: j['planCode'] as String?,
        planName: j['planName'] as String?,
        hasAccess: j['hasAccess'] as bool? ?? false,
        trialAvailable: j['trialAvailable'] as bool? ?? false,
        subscription: j['subscription'] == null ? null : SubscriptionDetails.fromJson(j['subscription'] as Map<String, dynamic>),
        pending: j['pending'] == null ? null : SubscriptionDetails.fromJson(j['pending'] as Map<String, dynamic>),
        lifetime: j['lifetime'] as bool? ?? false,
        grantEndsAt: parseInstantOrNull(j['grantEndsAt']),
        pendingUpgrade: j['pendingUpgrade'] == null ? null : PendingUpgrade.fromJson(j['pendingUpgrade'] as Map<String, dynamic>),
        clientsOverFreePlan: _intOrNull(j['clientsOverFreePlan']),
      );

  final String? planCode, planName;
  final bool hasAccess, trialAvailable, lifetime;
  final SubscriptionDetails? subscription, pending;
  final DateTime? grantEndsAt;
  final PendingUpgrade? pendingUpgrade;

  /// Profissional sem assinatura, bloqueado por ter mais alunos do que o Base atende.
  final int? clientsOverFreePlan;
}

/// Cartão: abrir [checkoutUrl]. PIX: mostrar o QR e o copia e cola.
class CheckoutResult {
  const CheckoutResult({
    required this.subscriptionId,
    required this.method,
    this.checkoutUrl,
    this.pixCode,
    this.pixQrCodeBase64,
    this.pixExpiresAt,
    this.withTrial = false,
  });

  factory CheckoutResult.fromJson(Map<String, dynamic> j) => CheckoutResult(
        subscriptionId: j['subscriptionId'] as String,
        method: j['method'] as String,
        checkoutUrl: j['checkoutUrl'] as String?,
        pixCode: j['pixCode'] as String?,
        pixQrCodeBase64: j['pixQrCodeBase64'] as String?,
        pixExpiresAt: parseInstantOrNull(j['pixExpiresAt']),
        withTrial: j['withTrial'] as bool? ?? false,
      );

  final String subscriptionId, method;
  final String? checkoutUrl, pixCode, pixQrCodeBase64;
  final DateTime? pixExpiresAt;
  final bool withTrial;
}

/// Plano liberado pelo admin: período gratuito até [endsAt]; sem fim, é um vitalício antigo.
class LifetimeGrant {
  LifetimeGrant.fromJson(Map<String, dynamic> j)
      : userId = j['userId'] as String,
        planCode = j['planCode'] as String,
        planName = j['planName'] as String,
        grantedAt = parseInstant(j['grantedAt']),
        endsAt = parseInstantOrNull(j['endsAt']);

  final String userId, planCode, planName;
  final DateTime grantedAt;
  final DateTime? endsAt;
}

class LifetimePlanOption {
  LifetimePlanOption.fromJson(Map<String, dynamic> j)
      : role = j['role'] as String,
        code = j['code'] as String,
        name = j['name'] as String;

  final String role, code, name;
}

/// Painel de usuários: quem tem acesso liberado e os planos que o admin pode conceder por papel.
class LifetimeOverview {
  LifetimeOverview.fromJson(Map<String, dynamic> j)
      : grants = _list(j['grants'], LifetimeGrant.fromJson),
        plans = _list(j['plans'], LifetimePlanOption.fromJson);

  final List<LifetimeGrant> grants;
  final List<LifetimePlanOption> plans;
}

/// Resultado da sincronização de produtos: criados agora, adotados do painel e os que já estavam ligados.
class ProductSync {
  ProductSync.fromJson(Map<String, dynamic> j)
      : created = (j['created'] as num).toInt(),
        existing = (j['existing'] as num).toInt(),
        adopted = _intOrNull(j['adopted']) ?? 0;

  final int created, existing, adopted;
}

/// Plano no painel do admin. `audience`: "student" ou "professional".
class AdminBillingPlan {
  AdminBillingPlan.fromJson(Map<String, dynamic> j)
      : code = j['code'] as String,
        audience = j['audience'] as String,
        name = j['name'] as String,
        description = j['description'] as String? ?? '',
        monthlyPriceCents = (j['monthlyPriceCents'] as num).toInt(),
        annualPriceCents = _intOrNull(j['annualPriceCents']) ?? 0,
        isFree = j['isFree'] as bool? ?? false,
        maxClients = _intOrNull(j['maxClients']),
        maxWorkoutRoutines = _intOrNull(j['maxWorkoutRoutines']),
        maxDiets = _intOrNull(j['maxDiets']),
        includesAiWorkout = j['includesAiWorkout'] as bool? ?? false,
        includesAiDiet = j['includesAiDiet'] as bool? ?? false,
        trialDays = _intOrNull(j['trialDays']) ?? 0,
        active = j['active'] as bool? ?? false,
        subscribers = _intOrNull(j['subscribers']) ?? 0,
        prices = _list(j['prices'], BillingPlanPrice.fromJson);

  final String code, audience, name, description;
  final int monthlyPriceCents, annualPriceCents, trialDays, subscribers;
  final bool isFree, includesAiWorkout, includesAiDiet, active;
  final int? maxClients, maxWorkoutRoutines, maxDiets;
  final List<BillingPlanPrice> prices;
}

/// Plano salvo e o que aconteceu com os produtos do gateway (erro = salvou, mas falta sincronizar).
class AdminBillingPlanSaved {
  AdminBillingPlanSaved.fromJson(Map<String, dynamic> j)
      : plan = AdminBillingPlan.fromJson(j['plan'] as Map<String, dynamic>),
        productSync = j['productSync'] == null ? null : ProductSync.fromJson(j['productSync'] as Map<String, dynamic>),
        productSyncError = j['productSyncError'] as String?;

  final AdminBillingPlan plan;
  final ProductSync? productSync;
  final String? productSyncError;
}

/// Formulário de criar/editar plano. Código e público só valem ao criar.
class BillingPlanForm {
  BillingPlanForm();

  BillingPlanForm.from(AdminBillingPlan p)
      : code = p.code,
        audience = p.audience,
        name = p.name,
        description = p.description,
        monthlyPriceCents = p.monthlyPriceCents,
        annualPriceCents = p.annualPriceCents,
        maxClients = p.maxClients,
        maxWorkoutRoutines = p.maxWorkoutRoutines,
        maxDiets = p.maxDiets,
        includesAiWorkout = p.includesAiWorkout,
        includesAiDiet = p.includesAiDiet,
        trialDays = p.trialDays,
        active = p.active;

  String code = '', audience = 'professional', name = '', description = '';
  int monthlyPriceCents = 0, annualPriceCents = 0, trialDays = 0;
  int? maxClients, maxWorkoutRoutines, maxDiets;
  bool includesAiWorkout = false, includesAiDiet = false, active = true;

  Map<String, Object?> toCreateJson() => {
        'code': code, 'audience': audience, 'name': name, 'description': description,
        'monthlyPriceCents': monthlyPriceCents, 'annualPriceCents': annualPriceCents, 'maxClients': maxClients, 'maxWorkoutRoutines': maxWorkoutRoutines,
        'maxDiets': maxDiets, 'includesAiWorkout': includesAiWorkout, 'includesAiDiet': includesAiDiet,
        'trialDays': trialDays,
      };

  Map<String, Object?> toUpdateJson() => {
        'name': name, 'description': description, 'monthlyPriceCents': monthlyPriceCents, 'annualPriceCents': annualPriceCents, 'maxClients': maxClients,
        'maxWorkoutRoutines': maxWorkoutRoutines, 'maxDiets': maxDiets, 'includesAiWorkout': includesAiWorkout,
        'includesAiDiet': includesAiDiet, 'trialDays': trialDays, 'active': active,
      };
}

/// `BillingText`: moeda, ciclo, forma de pagamento e situação.
abstract final class BillingText {
  /// Valor sem o "R$" (o símbolo é a unidade, desenhada à parte): `N2` do pt-BR.
  static String amount(int cents) {
    final neg = cents < 0;
    final abs = cents.abs();
    final whole = (abs ~/ 100).toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
    return '${neg ? '-' : ''}$whole,${(abs % 100).toString().padLeft(2, '0')}';
  }

  static String date(DateTime? date) => date == null ? '—' : fmtDate(date);

  /// À venda. O semestral saiu em 22/12/2026, mas quem já assinava segue com ele.
  static const cycles = ['monthly', 'annual'];

  static String clients(int max) => max == 1 ? '1 aluno ou paciente' : 'Até $max alunos ou pacientes';

  static bool _unlimited(BillingPlan p) =>
      !p.isFree &&
      p.maxClients == null &&
      p.maxWorkoutRoutines == null &&
      p.maxDiets == null &&
      !p.includesAiWorkout &&
      !p.includesAiDiet;

  /// O que o plano inclui, em frases curtas para a lista do card.
  static List<String> features(BillingPlan p) => [
        if (p.maxClients case final max?) clients(max) else if (_unlimited(p)) 'Alunos e pacientes ilimitados',
        if (!p.isFree && (p.maxClients != null || _unlimited(p))) ...[
          'Temporada: periodização com fases, carga e marcos',
          'Endurance: corrida, bike e natação',
        ],
        if (p.includesAiWorkout) 'Treinos criados com IA',
        if (p.includesAiDiet) 'Dieta criada com IA',
        if (p.maxWorkoutRoutines case final routines?) 'Até $routines rotinas de treino',
        if (p.maxDiets case final diets?) diets == 1 ? '1 dieta' : 'Até $diets dietas',
      ];

  static String cycle(String c) => switch (c) {
        'monthly' => 'Mensal',
        'semiannual' => 'Semestral',
        'annual' => 'Anual',
        _ => c,
      };

  /// "/mês", "a cada 6 meses", "por ano".
  static String period(String c) => switch (c) {
        'monthly' => '/mês',
        'semiannual' => 'a cada 6 meses',
        'annual' => 'por ano',
        _ => '',
      };

  static String method(String m) => switch (m) {
        'card' => 'Cartão de crédito',
        'pix' => 'PIX',
        _ => m,
      };

  static String status(String s) => switch (s) {
        'pending' => 'Aguardando pagamento',
        'trialing' => 'Em teste grátis',
        'active' => 'Ativa',
        'canceled' => 'Cancelada',
        _ => s,
      };
}
