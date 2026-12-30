import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../auth/auth_api.dart' show readError;
import '../auth/models.dart' show formatDateOnly;
import '../finance/finance_models.dart';
import '../training/training_models.dart' show Json, jsonList;
import 'api_client.dart';
import 'api_result.dart';

/// `FinanceApi.cs`: financeiro do profissional (api/financeiro), o "meu" do aluno e o painel do
/// admin (api/admin/financeiro). Completo: o admin (F9) usa a mesma classe.
class FinanceApi {
  FinanceApi(this._api);
  final ApiClient _api;

  static const _base = 'api/financeiro';
  static const loadError = 'Não foi possível carregar o financeiro.';
  static const saveError = 'Não foi possível salvar.';

  Future<ApiResult<T>> _get<T>(String path, T Function(Json) parse) =>
      _api.call('GET', path, parse: (d) => parse(d as Json), fallbackError: loadError);

  Future<ApiResult<List<T>>> _list<T>(String path, T Function(Json) parse) =>
      _api.call('GET', path, parse: (d) => jsonList(d, parse), fallbackError: loadError);

  Future<ApiResult<T>> _send<T>(
    String method,
    String path,
    Object? body,
    T Function(Json) parse, [
    String error = saveError,
  ]) => _api.call(method, path, body: body, parse: (d) => parse(d as Json), fallbackError: error);

  Future<ApiResult<FinanceSummary>> summary() => _get('$_base/resumo', FinanceSummary.fromJson);

  // ---------- Planos ----------

  Future<ApiResult<List<FinancePlan>>> plans() => _list('$_base/planos', FinancePlan.fromJson);

  Future<ApiResult<FinancePlan>> savePlan(String? id, SaveFinancePlanRequest request) => id == null
      ? _send('POST', '$_base/planos', request.toJson(), FinancePlan.fromJson)
      : _send('PUT', '$_base/planos/$id', request.toJson(), FinancePlan.fromJson);

  Future<ApiResult<bool>> deletePlan(String id) =>
      _api.callNoContent('DELETE', '$_base/planos/$id', fallbackError: 'Não foi possível excluir o plano.');

  // ---------- Assinaturas ----------

  Future<ApiResult<List<FinanceSubscription>>> subscriptions() =>
      _list('$_base/assinaturas', FinanceSubscription.fromJson);

  Future<ApiResult<FinanceSubscription>> createSubscription(CreateFinanceSubscriptionRequest request) =>
      _send('POST', '$_base/assinaturas', request.toJson(), FinanceSubscription.fromJson);

  Future<ApiResult<FinanceSubscription>> updateSubscription(String id, UpdateFinanceSubscriptionRequest request) =>
      _send('PUT', '$_base/assinaturas/$id', request.toJson(), FinanceSubscription.fromJson);

  Future<ApiResult<FinanceSubscription>> pause(String id, DateTime until) =>
      _send('POST', '$_base/assinaturas/$id/pausar', {'until': formatDateOnly(until)}, FinanceSubscription.fromJson);

  Future<ApiResult<FinanceSubscription>> resume(String id) =>
      _send('POST', '$_base/assinaturas/$id/reativar', const <String, Object?>{}, FinanceSubscription.fromJson);

  Future<ApiResult<FinanceSubscription>> end(String id, String? reason) =>
      _send('POST', '$_base/assinaturas/$id/encerrar', {'reason': reason}, FinanceSubscription.fromJson);

  // ---------- Cobranças ----------

  /// Uma página da lista (50 por vez), já filtrada; os contadores dos chips vêm junto.
  Future<ApiResult<ChargePage>> charges(String filter, {int page = 1, int pageSize = 50, String? search}) {
    final q = search?.trim() ?? '';
    return _get(
      '$_base/cobrancas?filter=${Uri.encodeQueryComponent(filter)}&page=$page&pageSize=$pageSize'
      '${q.isEmpty ? '' : '&search=${Uri.encodeQueryComponent(q)}'}',
      ChargePage.fromJson,
    );
  }

  Future<ApiResult<ChargeDetail>> charge(String id) => _get('$_base/cobrancas/$id', ChargeDetail.fromJson);

  Future<ApiResult<Charge>> createCharge(CreateChargeRequest request) =>
      _send('POST', '$_base/cobrancas', request.toJson(), Charge.fromJson);

  Future<ApiResult<Charge>> pay(String id, PayChargeRequest request) =>
      _send('POST', '$_base/cobrancas/$id/recebi', request.toJson(), Charge.fromJson);

  /// Baixa em lote (data de hoje, sem encargos). Devolve quantas foram pagas.
  Future<ApiResult<int>> payBatch(List<String> ids) => _api.call(
    'POST',
    '$_base/cobrancas/recebi',
    body: {'ids': ids},
    parse: (d) => (d as num).toInt(),
    fallbackError: saveError,
  );

  Future<ApiResult<Charge>> undo(String id) =>
      _send('POST', '$_base/cobrancas/$id/desfazer-baixa', const <String, Object?>{}, Charge.fromJson);

  Future<ApiResult<Charge>> changeDue(String id, DateTime dueDate) =>
      _send('PUT', '$_base/cobrancas/$id/vencimento', {'dueDate': formatDateOnly(dueDate)}, Charge.fromJson);

  Future<ApiResult<Charge>> discount(String id, int discountCents) =>
      _send('PUT', '$_base/cobrancas/$id/desconto', {'discountCents': discountCents}, Charge.fromJson);

  Future<ApiResult<Charge>> cancel(String id) =>
      _send('POST', '$_base/cobrancas/$id/cancelar', const <String, Object?>{}, Charge.fromJson);

  Future<ApiResult<NoticePreview>> preview(String id, [String? template]) => _get(
    '$_base/cobrancas/$id/mensagem${template == null ? '' : '?modelo=${Uri.encodeQueryComponent(template)}'}',
    NoticePreview.fromJson,
  );

  Future<ApiResult<SendNoticeResult>> sendNotice(String id, SendNoticeRequest request) =>
      _send('POST', '$_base/cobrancas/$id/avisos', request.toJson(), SendNoticeResult.fromJson);

  Future<ApiResult<List<WhatsAppQueueItem>>> whatsAppQueue() =>
      _list('$_base/fila-whatsapp', WhatsAppQueueItem.fromJson);

  /// Alunos com cobrança atrasada há [days] dias ou mais (o selo da lista de alunos).
  Future<ApiResult<List<LateStudent>>> lateStudents(int days) =>
      _list('$_base/alunos-atrasados?dias=$days', LateStudent.fromJson);

  // ---------- Régua ----------

  Future<ApiResult<FinanceSettings>> settings() => _get('$_base/regua', FinanceSettings.fromJson);

  Future<ApiResult<FinanceSettings>> saveSettings(FinanceSettings settings) =>
      _send('PUT', '$_base/regua', settings.toJson(), FinanceSettings.fromJson);

  /// CSV do mês (bytes crus, fora do envelope).
  Future<ApiResult<Uint8List>> exportMonth(int year, int month) async {
    const error = 'Não foi possível exportar o mês.';
    try {
      final r = await _api.send(
        () => http.Request('GET', _api.baseUrl.resolve('$_base/exportar?ano=$year&mes=$month')),
      );
      if (r.statusCode < 200 || r.statusCode >= 300) return ApiResult.fail(readError(r) ?? error);
      return ApiResult.ok(r.bodyBytes);
    } catch (_) {
      return const ApiResult.fail(error);
    }
  }

  // ---------- Aluno ----------

  Future<ApiResult<List<StudentFinance>>> mine() => _list('$_base/meu', StudentFinance.fromJson);

  /// O financeiro do aluno com um profissional só (o cartão do personal em /assinatura).
  /// Valor nulo quando não há nada com ele.
  Future<ApiResult<StudentFinance?>> mineFor(String professionalId) async {
    final all = await mine();
    return all.isSuccess
        ? ApiResult.ok(all.value!.where((f) => f.professionalId == professionalId).firstOrNull)
        : ApiResult.fail(all.error!);
  }

  Future<ApiResult<bool>> reportPayment(String chargeId) => _api.callNoContent(
    'POST',
    '$_base/meu/cobrancas/$chargeId/avisar-pagamento',
    body: const <String, Object?>{},
    fallbackError: 'Não foi possível avisar.',
  );

  /// Gera (ou devolve o vigente) o PIX da cobrança pelo Clutch.
  Future<ApiResult<StudentPix>> pix(String chargeId) => _send(
    'POST',
    '$_base/meu/cobrancas/$chargeId/pix',
    const <String, Object?>{},
    StudentPix.fromJson,
    'Não foi possível gerar o PIX.',
  );

  Future<ApiResult<StudentPix>> pixStatus(String chargeId) =>
      _get('$_base/meu/cobrancas/$chargeId/pix', StudentPix.fromJson);

  Future<ApiResult<PaymentOptions>> paymentOptions(String chargeId) =>
      _get('$_base/meu/cobrancas/$chargeId/pagamento', PaymentOptions.fromJson);

  /// Gera o PIX ou a página do cartão na conta do profissional no Asaas.
  Future<ApiResult<StudentPayment>> startPayment(
    String chargeId, {
    required FinanceMethod method,
    required int installments,
    String? payerName,
    String? payerTaxId,
  }) => _send(
    'POST',
    '$_base/meu/cobrancas/$chargeId/pagamento',
    {'method': method.index, 'installments': installments, 'payerName': payerName, 'payerTaxId': payerTaxId},
    StudentPayment.fromJson,
    'Não foi possível gerar o pagamento.',
  );

  Future<ApiResult<StudentPayment>> paymentStatus(String paymentId) =>
      _get('$_base/meu/pagamentos/$paymentId', StudentPayment.fromJson);

  // ---------- Receber pelo app (conta no Asaas) ----------

  Future<ApiResult<ReceiverAccount>> receiverAccount() =>
      _get('$_base/conta-de-recebimento', ReceiverAccount.fromJson);

  Future<ApiResult<ReceiverAccount>> openReceiverAccount(OpenReceiverAccountRequest request) => _send(
    'POST',
    '$_base/conta-de-recebimento',
    request.toJson(),
    ReceiverAccount.fromJson,
    'Não foi possível enviar o cadastro.',
  );

  Future<ApiResult<FinancePayout>> withdrawFromAccount(int amountCents) => _send(
    'POST',
    '$_base/conta-de-recebimento/saques',
    {'amountCents': amountCents},
    FinancePayout.fromJson,
    'Não foi possível sacar agora.',
  );

  Future<ApiResult<List<ProfessionalPayment>>> chargePayments(String chargeId) =>
      _list('$_base/cobrancas/$chargeId/pagamentos', ProfessionalPayment.fromJson);

  Future<ApiResult<ProfessionalPayment>> refundPayment(String paymentId) => _send(
    'POST',
    '$_base/pagamentos/$paymentId/estornar',
    const <String, Object?>{},
    ProfessionalPayment.fromJson,
    'Não foi possível estornar agora.',
  );

  // ---------- Receber pelo Clutch (o jeito antigo) ----------

  Future<ApiResult<FinanceReceiver>> receiver() => _get('$_base/receber-pelo-clutch', FinanceReceiver.fromJson);

  Future<ApiResult<FinanceReceiver>> activateReceiver(ActivateReceiverRequest request) =>
      _send('POST', '$_base/receber-pelo-clutch', request.toJson(), FinanceReceiver.fromJson);

  Future<ApiResult<FinancePayout>> withdraw(int amountCents) => _send(
    'POST',
    '$_base/receber-pelo-clutch/saques',
    {'amountCents': amountCents},
    FinancePayout.fromJson,
    'Não foi possível sacar agora.',
  );

  // ---------- Admin ----------

  static const _admin = 'api/admin/financeiro';

  Future<ApiResult<ClutchCommission>> commission() => _get('$_admin/comissao', ClutchCommission.fromJson);

  Future<ApiResult<ClutchOverview>> overview(DateTime from, DateTime to) =>
      _get('$_admin/resumo?de=${formatDateOnly(from)}&ate=${formatDateOnly(to)}', ClutchOverview.fromJson);

  Future<ApiResult<ClutchCommission>> setCommission(double? percent) =>
      _send('PUT', '$_admin/comissao', {'percent': percent}, ClutchCommission.fromJson);
}
