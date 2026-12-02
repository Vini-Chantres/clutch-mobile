/// Período (datas inclusivas) das telas de histórico (`HistoryPeriod.cs`). A tela pede à
/// API só esse intervalo, em vez de tudo desde o primeiro registro.
class HistoryPeriod {
  HistoryPeriod(DateTime from, DateTime to) : from = _day(from), to = _day(to);

  final DateTime from, to;

  /// Atalhos do filtro; o primeiro é o padrão.
  static const presetDays = [30, 60, 90];

  /// Mesmo teto da API: intervalo escolhido com mais dias que isto é recusado lá.
  static const maxDays = 400;

  static DateTime get today => _day(DateTime.now());

  /// Os últimos [days] dias, contando hoje.
  static HistoryPeriod lastDays(int days, {DateTime? today}) {
    final t = _day(today ?? DateTime.now());
    return HistoryPeriod(DateTime(t.year, t.month, t.day - (days - 1)), t);
  }

  static HistoryPeriod get defaultPeriod => lastDays(presetDays.first);

  /// Diferença em dias de calendário, à prova de horário de verão (DateOnly.DayNumber no APP).
  int get spanDays => DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  /// Mesmas regras e mensagens do `PeriodFilter.ApplyCustom`. `null` quando é válido.
  String? validate() {
    if (from.isAfter(to)) return 'A data inicial deve ser anterior ou igual à final.';
    if (spanDays > maxDays) return 'O período deve ter no máximo $maxDays dias.';
    return null;
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  bool operator ==(Object other) => other is HistoryPeriod && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}
