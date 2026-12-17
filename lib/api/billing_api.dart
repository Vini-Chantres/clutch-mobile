import '../billing/billing_models.dart';
import 'api_client.dart';
import 'api_result.dart';

/// `BillingApi.cs` inteiro: assinatura do usuário e o painel de planos do admin (F9).
class BillingApi {
  const BillingApi(this._api);

  final ApiClient _api;

  static Map<String, dynamic> _m(dynamic d) => d as Map<String, dynamic>;
  static SubscriptionStatus _status(dynamic d) => SubscriptionStatus.fromJson(_m(d));

  Future<ApiResult<List<BillingPlan>>> listPlans() => _api.call('GET', 'api/billing/plans',
      parse: (d) => [for (final x in d as List) BillingPlan.fromJson(_m(x))]);

  /// Página de preços do site: não exige login.
  Future<ApiResult<PublicBillingPlans>> listPublicPlans() =>
      _api.call('GET', 'api/billing/plans/public', parse: (d) => PublicBillingPlans.fromJson(_m(d)));

  Future<ApiResult<SubscriptionStatus>> getSubscription() =>
      _api.call('GET', 'api/billing/subscription', parse: _status);

  Future<ApiResult<CheckoutResult>> startCheckout(String planCode, String cycle, String method) =>
      _api.call('POST', 'api/billing/checkout',
          body: {'planCode': planCode, 'cycle': cycle, 'method': method},
          parse: (d) => CheckoutResult.fromJson(_m(d)));

  /// Pede à API que confira no gateway se o pagamento pendente já caiu.
  Future<ApiResult<SubscriptionStatus>> sync() => _api.call('POST', 'api/billing/subscription/sync', parse: _status);

  Future<ApiResult<SubscriptionStatus>> cancel() => _api.call('POST', 'api/billing/subscription/cancel', parse: _status);

  /// Sobe de nível no mesmo ciclo; no cartão vale na hora, no PIX quando a diferença cair.
  Future<ApiResult<SubscriptionStatus>> upgrade(String planCode) =>
      _api.call('POST', 'api/billing/subscription/upgrade', body: {'planCode': planCode}, parse: _status);

  // --- Admin: período gratuito (substituiu a concessão de vitalício) ---
  Future<ApiResult<LifetimeOverview>> getLifetimeOverview() =>
      _api.call('GET', 'api/admin/billing/lifetime', parse: (d) => LifetimeOverview.fromJson(_m(d)));

  Future<ApiResult<LifetimeGrant>> grantLifetime(String userId, String planCode, int days) =>
      _api.call('PUT', 'api/admin/billing/users/$userId/lifetime',
          body: {'planCode': planCode, 'days': days}, parse: (d) => LifetimeGrant.fromJson(_m(d)));

  Future<ApiResult<bool>> revokeLifetime(String userId) =>
      _api.callNoContent('DELETE', 'api/admin/billing/users/$userId/lifetime');

  /// Cria (ou adota, se já existirem no painel) os produtos do cartão no gateway.
  Future<ApiResult<ProductSync>> syncProducts() =>
      _api.call('POST', 'api/admin/billing/products/sync', parse: (d) => ProductSync.fromJson(_m(d)));

  /// Todos os planos (inclusive desativados), com preços e quantos assinam.
  Future<ApiResult<List<AdminBillingPlan>>> listAdminPlans() => _api.call('GET', 'api/admin/billing/plans',
      parse: (d) => [for (final x in d as List) AdminBillingPlan.fromJson(_m(x))]);

  Future<ApiResult<AdminBillingPlanSaved>> createPlan(BillingPlanForm form) => _api.call(
      'POST', 'api/admin/billing/plans',
      body: form.toCreateJson(), parse: (d) => AdminBillingPlanSaved.fromJson(_m(d)));

  Future<ApiResult<AdminBillingPlanSaved>> updatePlan(String code, BillingPlanForm form) => _api.call(
      'PUT', 'api/admin/billing/plans/${Uri.encodeComponent(code)}',
      body: form.toUpdateJson(), parse: (d) => AdminBillingPlanSaved.fromJson(_m(d)));
}
