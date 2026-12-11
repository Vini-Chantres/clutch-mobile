/// `ApiResult<T>` do APP: falha esperada (credencial inválida, rede) vira [error], sem
/// exceção para a tela tratar. Sucesso pode ter [value] nulo (204, "nada configurado").
class ApiResult<T> {
  const ApiResult.ok(this.value)
      : isSuccess = true,
        error = null,
        statusCode = null;

  const ApiResult.fail(String this.error, {this.statusCode})
      : isSuccess = false,
        value = null;

  final bool isSuccess;
  final T? value;
  final String? error;

  /// Status HTTP da falha quando a API respondeu; nulo em erro de rede ou tempo esgotado.
  final int? statusCode;
}
