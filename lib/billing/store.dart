import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../api/billing_api.dart';
import 'billing_models.dart';

/// Produto à venda na loja, com o preço que ela vai cobrar.
class StoreOffer {
  const StoreOffer(this.productId, this.priceCents, {this.product, this.offerToken, this.trial = false});

  final String productId;
  final int priceCents;
  final ProductDetails? product;

  /// Android: a oferta escolhida (com ou sem teste grátis).
  final String? offerToken;
  final bool trial;
}

/// A loja do aparelho. Trocável nos testes, que não têm Google Play nem App Store.
abstract interface class Store {
  /// O nome que a API usa: `googleplay` ou `appstore`.
  String get id;
  Stream<List<PurchaseDetails>> get purchases;

  /// Só o que está à venda em reais; vazio quando a loja não responde.
  Future<Map<String, StoreOffer>> offers(Set<String> productIds, {required bool trial});

  /// Abre a compra da loja; o resultado chega em [purchases].
  Future<void> buy(StoreOffer offer, {required String userId, required bool upgrade});
  Future<void> restore();
  Future<void> finish(PurchaseDetails purchase);
}

class StoreException implements Exception {
  const StoreException(this.message);
  final String message;
}

class DeviceStore implements Store {
  final InAppPurchase _iap = InAppPurchase.instance;
  final bool _android = defaultTargetPlatform == TargetPlatform.android;

  @override
  String get id => _android ? 'googleplay' : 'appstore';

  @override
  Stream<List<PurchaseDetails>> get purchases => _iap.purchaseStream;

  @override
  Future<Map<String, StoreOffer>> offers(Set<String> productIds, {required bool trial}) async {
    if (!await _iap.isAvailable()) return const {};
    final found = await _iap.queryProductDetails(productIds);
    final offers = <String, StoreOffer>{};
    for (final product in found.productDetails.where((p) => p.currencyCode == 'BRL')) {
      final offer = _offer(product);
      // No Android cada oferta do mesmo produto vem separada: a do teste só entra se ele ainda vale.
      if (offer.trial && !trial) continue;
      if (offers[product.id] == null || offer.trial) offers[product.id] = offer;
    }
    return offers;
  }

  static StoreOffer _offer(ProductDetails product) {
    if (product is GooglePlayProductDetails && product.subscriptionIndex != null) {
      final phases = product.productDetails.subscriptionOfferDetails![product.subscriptionIndex!].pricingPhases;
      // A última fase é o preço que se repete; antes dela pode vir o teste, de graça.
      return StoreOffer(product.id, phases.last.priceAmountMicros ~/ 10000,
          product: product, offerToken: product.offerToken, trial: phases.first.priceAmountMicros == 0);
    }
    // Na App Store o teste é aplicado pela própria Apple, conforme o Apple ID.
    return StoreOffer(product.id, (product.rawPrice * 100).round(), product: product);
  }

  @override
  Future<void> buy(StoreOffer offer, {required String userId, required bool upgrade}) async {
    final PurchaseParam param;
    if (_android) {
      param = GooglePlayPurchaseParam(
        productDetails: offer.product!,
        applicationUserName: userId,
        offerToken: offer.offerToken,
        changeSubscriptionParam: upgrade ? await _currentOnGoogle() : null,
      );
    } else {
      // Na App Store a troca de plano é automática dentro do mesmo grupo de assinaturas.
      param = PurchaseParam(productDetails: offer.product!, applicationUserName: userId);
    }
    if (!await _iap.buyNonConsumable(purchaseParam: param)) {
      throw const StoreException('Não foi possível abrir a compra na loja.');
    }
  }

  Future<ChangeSubscriptionParam> _currentOnGoogle() async {
    final past = await _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>().queryPastPurchases();
    final current = past.pastPurchases.where((p) => p.productID.startsWith('clutch.')).firstOrNull;
    // Sem a compra atual o Google criaria uma segunda assinatura, cobrada junto com a primeira.
    if (current == null) {
      throw const StoreException('Abra a Play Store com a conta Google que fez a assinatura para trocar de plano.');
    }
    return ChangeSubscriptionParam(oldPurchaseDetails: current, replacementMode: ReplacementMode.chargeProratedPrice);
  }

  @override
  Future<void> restore() => _iap.restorePurchases();

  @override
  Future<void> finish(PurchaseDetails purchase) => _iap.completePurchase(purchase);
}

/// Escuta a loja durante a vida toda do app: a compra pode ser confirmada depois que a tela
/// fechou. Cada compra vai para a API, que confere com a loja e libera o plano.
class StorePurchases extends ChangeNotifier {
  StorePurchases(this._api, [this.store]) {
    _subscription = store?.purchases.listen(_onPurchases, onError: (_) => _set(error: _failed));
  }

  static const _failed = 'A loja não concluiu a compra. Tente de novo.';

  final BillingApi _api;

  /// Nulo onde não há loja (testes).
  final Store? store;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  bool busy = false;
  String? error, info;

  /// Situação depois da última compra confirmada pela API.
  SubscriptionStatus? confirmed;

  void _set({bool busy = false, String? error, String? info, SubscriptionStatus? confirmed}) {
    this.busy = busy;
    this.error = error;
    this.info = info;
    this.confirmed = confirmed;
    notifyListeners();
  }

  Future<void> buy(StoreOffer offer, {required String userId, required bool upgrade}) async {
    _set(busy: true);
    try {
      await store!.buy(offer, userId: userId, upgrade: upgrade);
      // A folha da loja cobre o app; se a pessoa desistir, a Apple nem sempre avisa.
      if (busy && error == null && confirmed == null) _set();
    } on StoreException catch (e) {
      _set(error: e.message);
    } on PlatformException {
      _set(error: _failed);
    }
  }

  /// Compra feita em outro aparelho ou que não chegou a ser confirmada aqui.
  Future<void> restore() async {
    _set(busy: true);
    try {
      await store!.restore();
      if (busy) _set(info: 'Se houver uma assinatura sua na loja, ela aparece aqui em instantes.');
    } catch (_) {
      _set(error: 'Não foi possível consultar suas compras na loja.');
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _set(info: 'O pagamento está pendente na loja. O plano é liberado assim que ele for confirmado.');
        case PurchaseStatus.canceled:
          _set();
          if (purchase.pendingCompletePurchase) await store!.finish(purchase);
        case PurchaseStatus.error:
          _set(error: _failed);
          if (purchase.pendingCompletePurchase) await store!.finish(purchase);
        case PurchaseStatus.purchased || PurchaseStatus.restored:
          await _register(purchase);
      }
    }
  }

  Future<void> _register(PurchaseDetails purchase) async {
    _set(busy: true);
    // Google: o token da compra. Apple: o id da transação.
    final id = store!.id == 'googleplay' ? purchase.verificationData.serverVerificationData : purchase.purchaseID;
    if (id == null || id.isEmpty) return _set(error: _failed);

    final result = await _api.registerStorePurchase(store!.id, id);
    if (!result.isSuccess) {
      // Não dá a compra por entregue: a loja a oferece de novo, ou devolve o dinheiro.
      return _set(error: result.error);
    }
    try {
      if (purchase.pendingCompletePurchase) await store!.finish(purchase);
    } on Object {
      // A API já liberou o plano; no Google ela mesma confirma a entrega.
    }
    _set(confirmed: result.value);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

/// Onde a pessoa troca a forma de pagamento ou cancela a assinatura comprada no app.
String manageStoreUrl(String method) => method == 'googleplay'
    ? 'https://play.google.com/store/account/subscriptions?package=br.app.clutch'
    : 'https://apps.apple.com/account/subscriptions';
