import '../auth/models.dart' show parseDateOnly;
import '../training/training_models.dart' show Json, jsonList;
import 'season_models.dart';

DateTime _date(Object? v) => parseDateOnly(v)!;

/// Carga da semana: planejada e feita (esforço × minutos). `done` nulo = ainda não começou.
class SeasonWeekProgress {
  const SeasonWeekProgress(this.week, this.start, this.planned, this.done, this.trainings, this.withoutEffort);
  factory SeasonWeekProgress.fromJson(Json j) => SeasonWeekProgress(j['week'] as int, _date(j['start']), j['planned'] as int,
      j['done'] as int?, j['trainings'] as int, j['withoutEffort'] as int);
  final int week;
  final DateTime start;
  final int planned;
  final int? done;
  final int trainings, withoutEffort;
}

/// Sugestão de semana leve para o personal aceitar ou recusar.
class SeasonLightSignal {
  const SeasonLightSignal(this.week, this.start, this.reasons);
  factory SeasonLightSignal.fromJson(Json j) =>
      SeasonLightSignal(j['week'] as int, _date(j['start']), [for (final r in (j['reasons'] as List)) r as String]);
  final int week;
  final DateTime start;
  final List<String> reasons;
}

class SeasonCompareItem {
  const SeasonCompareItem(this.label, this.unit, this.before, this.after);
  factory SeasonCompareItem.fromJson(Json j) => SeasonCompareItem(
      j['label'] as String, j['unit'] as String, (j['before'] as num?)?.toDouble(), (j['after'] as num?)?.toDouble());
  final String label, unit;
  final double? before, after;
}

/// Proposta da próxima temporada: o rascunho pronto para criar, o plano e o antes × depois.
class SeasonNextProposal {
  const SeasonNextProposal(this.draft, this.plan, this.beforeAt, this.afterAt, this.compare);
  factory SeasonNextProposal.fromJson(Json j) {
    final d = (j['draft'] as Json)['season'] as Json;
    return SeasonNextProposal(
      SeasonDraft(
        objective: d['objective'] as String,
        startDate: _date(d['startDate']),
        durationWeeks: d['durationWeeks'] as int,
        deloadMode: d['deloadMode'] as String,
        distribution: d['distribution'] as String,
        firstPhaseSource: d['firstPhaseSource'] as String?,
        modalities: jsonList(d['modalities'], SeasonModality.fromJson),
        events: jsonList(d['events'], SeasonEvent.fromJson),
        basePlanId: d['basePlanId'] as String?,
      ),
      SeasonPlan.fromJson(j['plan'] as Json),
      j['beforeAt'] == null ? null : DateTime.parse(j['beforeAt'] as String).toLocal(),
      j['afterAt'] == null ? null : DateTime.parse(j['afterAt'] as String).toLocal(),
      jsonList(j['compare'], SeasonCompareItem.fromJson),
    );
  }
  final SeasonDraft draft;
  final SeasonPlan plan;
  final DateTime? beforeAt, afterAt;
  final List<SeasonCompareItem> compare;
}

/// Acompanhamento da temporada (fase 3).
class SeasonProgress {
  const SeasonProgress(this.currentWeek, this.canManage, this.weeks, this.signal, this.next);
  factory SeasonProgress.fromJson(Json j) => SeasonProgress(
        j['currentWeek'] as int,
        j['canManage'] as bool,
        jsonList(j['weeks'], SeasonWeekProgress.fromJson),
        j['signal'] == null ? null : SeasonLightSignal.fromJson(j['signal'] as Json),
        j['next'] == null ? null : SeasonNextProposal.fromJson(j['next'] as Json),
      );
  final int currentWeek;
  final bool canManage;
  final List<SeasonWeekProgress> weeks;
  final SeasonLightSignal? signal;
  final SeasonNextProposal? next;

  SeasonProgress withoutSignal() => SeasonProgress(currentWeek, canManage, weeks, null, next);
}
