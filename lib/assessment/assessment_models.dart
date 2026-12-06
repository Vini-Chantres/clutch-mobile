import '../app/format.dart';
import '../auth/models.dart' show formatDateOnly, parseDateOnly;
import '../training/training_models.dart' show Json, jsonDouble, jsonList, jsonStrings;

// `AssessmentModels.cs` + `PresencialModels.cs`: espelham os DTOs de Application.Assessments
// na API (JSON em camelCase). `decimal` vira `double`; `DateOnly` vira `DateTime` à meia-noite
// local; `JsonElement` vira o JSON decodificado (`Map`/`List`).

int? _int(Object? v) => (v as num?)?.toInt();
List<String> _strings(Object? v) => jsonStrings(v) ?? const [];

class MedicamentoInput {
  const MedicamentoInput(this.nome, this.dosagem, this.frequencia);
  final String nome;
  final String? dosagem, frequencia;
  Json toJson() => {'nome': nome, 'dosagem': dosagem, 'frequencia': frequencia};
}

class MedicamentoView {
  const MedicamentoView(this.id, this.nome, this.dosagem, this.frequencia);
  final String id, nome;
  final String? dosagem, frequencia;
  factory MedicamentoView.fromJson(Json j) =>
      MedicamentoView(j['id'] as String, j['nome'] as String, j['dosagem'] as String?, j['frequencia'] as String?);
}

class DorInput {
  const DorInput(this.region, this.label, this.intensity, this.note, [this.antiga = false]);
  final String region, label;
  final int intensity;
  final String? note;
  final bool antiga;
  Json toJson() => {'region': region, 'label': label, 'intensity': intensity, 'note': note, 'antiga': antiga};
}

class DorView {
  const DorView(this.id, this.region, this.label, this.intensity, this.note, [this.antiga = false]);
  final String id, region, label;
  final int intensity;
  final String? note;
  final bool antiga;
  factory DorView.fromJson(Json j) => DorView(j['id'] as String, j['region'] as String, j['label'] as String,
      _int(j['intensity']) ?? 0, j['note'] as String?, j['antiga'] as bool? ?? false);
}

class Vo2StageInput {
  const Vo2StageInput(this.stageNumber, this.speed, this.heartRate, this.borg);
  final int stageNumber;
  final double speed;
  final int? heartRate, borg;
  Json toJson() => {'stageNumber': stageNumber, 'speed': speed, 'heartRate': heartRate, 'borg': borg};
}

class Vo2StageView {
  const Vo2StageView(this.id, this.stageNumber, this.speed, this.heartRate, this.borg, this.vo2Estimated);
  final String id;
  final int stageNumber;
  final double speed;
  final int? heartRate, borg;
  final double? vo2Estimated;
  factory Vo2StageView.fromJson(Json j) => Vo2StageView(j['id'] as String, _int(j['stageNumber']) ?? 0,
      jsonDouble(j['speed']) ?? 0, _int(j['heartRate']), _int(j['borg']), jsonDouble(j['vo2Estimated']));
}

/// `CompositionInput`: o que a tela manda. Os nomes seguem o C#.
class CompositionInput {
  const CompositionInput({
    this.weight, this.height, this.neck, this.shoulder, this.chest, this.waist, this.abdomen, this.hip,
    this.arm, this.thigh, this.calf,
    this.skinfoldTriceps, this.skinfoldSubscapular, this.skinfoldChest, this.skinfoldAxilla,
    this.skinfoldSuprailiac, this.skinfoldAbdominal, this.skinfoldThigh,
    this.armRight, this.armLeft, this.armContractedRight, this.armContractedLeft,
    this.thighRight, this.thighLeft, this.calfRight, this.calfLeft,
    this.scaleBodyFat, this.scaleMuscleMass, this.scaleWater, this.scaleVisceralFat,
    this.forearmRight, this.forearmLeft,
  });

  final double? weight, height, neck, shoulder, chest, waist, abdomen, hip, arm, thigh, calf;
  final double? skinfoldTriceps, skinfoldSubscapular, skinfoldChest, skinfoldAxilla;
  final double? skinfoldSuprailiac, skinfoldAbdominal, skinfoldThigh;
  final double? armRight, armLeft, armContractedRight, armContractedLeft;
  final double? thighRight, thighLeft, calfRight, calfLeft;
  final double? scaleBodyFat, scaleMuscleMass, scaleWater;
  final int? scaleVisceralFat;
  final double? forearmRight, forearmLeft;

  Json toJson() => {
        'weight': weight, 'height': height, 'neck': neck, 'shoulder': shoulder, 'chest': chest, 'waist': waist,
        'abdomen': abdomen, 'hip': hip, 'arm': arm, 'thigh': thigh, 'calf': calf,
        'skinfoldTriceps': skinfoldTriceps, 'skinfoldSubscapular': skinfoldSubscapular, 'skinfoldChest': skinfoldChest,
        'skinfoldAxilla': skinfoldAxilla, 'skinfoldSuprailiac': skinfoldSuprailiac,
        'skinfoldAbdominal': skinfoldAbdominal, 'skinfoldThigh': skinfoldThigh,
        'armRight': armRight, 'armLeft': armLeft, 'armContractedRight': armContractedRight,
        'armContractedLeft': armContractedLeft, 'thighRight': thighRight, 'thighLeft': thighLeft,
        'calfRight': calfRight, 'calfLeft': calfLeft,
        'scaleBodyFat': scaleBodyFat, 'scaleMuscleMass': scaleMuscleMass, 'scaleWater': scaleWater,
        'scaleVisceralFat': scaleVisceralFat, 'forearmRight': forearmRight, 'forearmLeft': forearmLeft,
      };
}

/// `CompositionView`. `bodyFatPercent`/`fatMass`/`leanMass` são pelas DOBRAS (ou pelo método
/// da presencial); os `*Tape`, pela FITA (Marinha dos EUA). Só se compara número do mesmo método.
class CompositionView {
  const CompositionView({
    this.weight, this.height, this.neck, this.shoulder, this.chest, this.waist, this.abdomen, this.hip,
    this.arm, this.thigh, this.calf,
    this.skinfoldTriceps, this.skinfoldSubscapular, this.skinfoldChest, this.skinfoldAxilla,
    this.skinfoldSuprailiac, this.skinfoldAbdominal, this.skinfoldThigh,
    this.bodyFatPercent, this.imc, this.waistHipRatio, this.fatMass, this.leanMass,
    this.armRight, this.armLeft, this.armContractedRight, this.armContractedLeft,
    this.thighRight, this.thighLeft, this.calfRight, this.calfLeft,
    this.bodyFatTapePercent, this.fatMassTape, this.leanMassTape, this.waistHeightRatio,
    this.scaleBodyFat, this.scaleMuscleMass, this.scaleWater, this.scaleVisceralFat,
    this.skinfoldBiceps, this.skinfoldCalf, this.forearmRight, this.forearmLeft,
    this.bodyFatMethod, this.densityFormula,
  });

  final double? weight, height, neck, shoulder, chest, waist, abdomen, hip, arm, thigh, calf;
  final double? skinfoldTriceps, skinfoldSubscapular, skinfoldChest, skinfoldAxilla;
  final double? skinfoldSuprailiac, skinfoldAbdominal, skinfoldThigh;
  final double? bodyFatPercent, imc, waistHipRatio, fatMass, leanMass;
  final double? armRight, armLeft, armContractedRight, armContractedLeft;
  final double? thighRight, thighLeft, calfRight, calfLeft;
  final double? bodyFatTapePercent, fatMassTape, leanMassTape, waistHeightRatio;
  final double? scaleBodyFat, scaleMuscleMass, scaleWater;
  final int? scaleVisceralFat;
  final double? skinfoldBiceps, skinfoldCalf, forearmRight, forearmLeft;

  /// Protocolo do `bodyFatPercent` na presencial; nulo em medida sem método.
  final String? bodyFatMethod, densityFormula;

  factory CompositionView.fromJson(Json j) {
    double? d(String k) => jsonDouble(j[k]);
    return CompositionView(
      weight: d('weight'), height: d('height'), neck: d('neck'), shoulder: d('shoulder'), chest: d('chest'),
      waist: d('waist'), abdomen: d('abdomen'), hip: d('hip'), arm: d('arm'), thigh: d('thigh'), calf: d('calf'),
      skinfoldTriceps: d('skinfoldTriceps'), skinfoldSubscapular: d('skinfoldSubscapular'),
      skinfoldChest: d('skinfoldChest'), skinfoldAxilla: d('skinfoldAxilla'),
      skinfoldSuprailiac: d('skinfoldSuprailiac'), skinfoldAbdominal: d('skinfoldAbdominal'),
      skinfoldThigh: d('skinfoldThigh'),
      bodyFatPercent: d('bodyFatPercent'), imc: d('imc'), waistHipRatio: d('waistHipRatio'),
      fatMass: d('fatMass'), leanMass: d('leanMass'),
      armRight: d('armRight'), armLeft: d('armLeft'), armContractedRight: d('armContractedRight'),
      armContractedLeft: d('armContractedLeft'), thighRight: d('thighRight'), thighLeft: d('thighLeft'),
      calfRight: d('calfRight'), calfLeft: d('calfLeft'),
      bodyFatTapePercent: d('bodyFatTapePercent'), fatMassTape: d('fatMassTape'), leanMassTape: d('leanMassTape'),
      waistHeightRatio: d('waistHeightRatio'),
      scaleBodyFat: d('scaleBodyFat'), scaleMuscleMass: d('scaleMuscleMass'), scaleWater: d('scaleWater'),
      scaleVisceralFat: _int(j['scaleVisceralFat']),
      skinfoldBiceps: d('skinfoldBiceps'), skinfoldCalf: d('skinfoldCalf'),
      forearmRight: d('forearmRight'), forearmLeft: d('forearmLeft'),
      bodyFatMethod: j['bodyFatMethod'] as String?, densityFormula: j['densityFormula'] as String?,
    );
  }
}

/// `ReadinessInput` e `ReadinessView` têm os mesmos campos.
class ReadinessView {
  const ReadinessView({this.energyLevel, this.fatigueLevel, this.sorenessLevel, this.sleepHours, this.notes});
  final int? energyLevel, fatigueLevel, sorenessLevel;
  final double? sleepHours;
  final String? notes;

  factory ReadinessView.fromJson(Json j) => ReadinessView(
      energyLevel: _int(j['energyLevel']), fatigueLevel: _int(j['fatigueLevel']),
      sorenessLevel: _int(j['sorenessLevel']), sleepHours: jsonDouble(j['sleepHours']), notes: j['notes'] as String?);

  Json toJson() => {
        'energyLevel': energyLevel, 'fatigueLevel': fatigueLevel, 'sorenessLevel': sorenessLevel,
        'sleepHours': sleepHours, 'notes': notes,
      };
}

typedef ReadinessInput = ReadinessView;

/// `PhysicalInput` e `PhysicalView` têm os mesmos campos.
class PhysicalView {
  const PhysicalView({
    this.bloodPressure, this.restingHeartRate, this.oxygenSaturation,
    this.gripRight, this.gripLeft, this.posteriorChainRight, this.posteriorChainLeft,
    this.kneeExtensionRight, this.kneeExtensionLeft, this.kneeFlexionRight, this.kneeFlexionLeft,
    this.sitReachRight, this.sitReachLeft, this.shoulderFlexRight, this.shoulderFlexLeft,
    this.kneeFlexionScoreRight, this.kneeFlexionScoreLeft,
    this.squatPlantar = false, this.squatKnee = false, this.squatLumbar = false, this.squatScapular = false,
    this.vo2Max, this.maxHeartRate, this.maxSpeed, this.recoveryHeartRate, this.vo2Notes,
    this.parecerGeral, this.direcionamento,
    this.isoDeadliftRight, this.isoDeadliftLeft, this.isoKneeExtensionRight, this.isoKneeExtensionLeft,
    this.isoKneeFlexionRight, this.isoKneeFlexionLeft,
  });

  final String? bloodPressure;
  final int? restingHeartRate, oxygenSaturation;
  final double? gripRight, gripLeft, posteriorChainRight, posteriorChainLeft;
  final double? kneeExtensionRight, kneeExtensionLeft, kneeFlexionRight, kneeFlexionLeft;
  final double? sitReachRight, sitReachLeft, shoulderFlexRight, shoulderFlexLeft;
  final int? kneeFlexionScoreRight, kneeFlexionScoreLeft;
  final bool squatPlantar, squatKnee, squatLumbar, squatScapular;
  final double? vo2Max;
  final int? maxHeartRate;
  final double? maxSpeed;
  final int? recoveryHeartRate;
  final String? vo2Notes, parecerGeral, direcionamento;
  final double? isoDeadliftRight, isoDeadliftLeft, isoKneeExtensionRight, isoKneeExtensionLeft;
  final double? isoKneeFlexionRight, isoKneeFlexionLeft;

  factory PhysicalView.fromJson(Json j) {
    double? d(String k) => jsonDouble(j[k]);
    return PhysicalView(
      bloodPressure: j['bloodPressure'] as String?, restingHeartRate: _int(j['restingHeartRate']),
      oxygenSaturation: _int(j['oxygenSaturation']),
      gripRight: d('gripRight'), gripLeft: d('gripLeft'),
      posteriorChainRight: d('posteriorChainRight'), posteriorChainLeft: d('posteriorChainLeft'),
      kneeExtensionRight: d('kneeExtensionRight'), kneeExtensionLeft: d('kneeExtensionLeft'),
      kneeFlexionRight: d('kneeFlexionRight'), kneeFlexionLeft: d('kneeFlexionLeft'),
      sitReachRight: d('sitReachRight'), sitReachLeft: d('sitReachLeft'),
      shoulderFlexRight: d('shoulderFlexRight'), shoulderFlexLeft: d('shoulderFlexLeft'),
      kneeFlexionScoreRight: _int(j['kneeFlexionScoreRight']), kneeFlexionScoreLeft: _int(j['kneeFlexionScoreLeft']),
      squatPlantar: j['squatPlantar'] as bool? ?? false, squatKnee: j['squatKnee'] as bool? ?? false,
      squatLumbar: j['squatLumbar'] as bool? ?? false, squatScapular: j['squatScapular'] as bool? ?? false,
      vo2Max: d('vo2Max'), maxHeartRate: _int(j['maxHeartRate']), maxSpeed: d('maxSpeed'),
      recoveryHeartRate: _int(j['recoveryHeartRate']), vo2Notes: j['vo2Notes'] as String?,
      parecerGeral: j['parecerGeral'] as String?, direcionamento: j['direcionamento'] as String?,
      isoDeadliftRight: d('isoDeadliftRight'), isoDeadliftLeft: d('isoDeadliftLeft'),
      isoKneeExtensionRight: d('isoKneeExtensionRight'), isoKneeExtensionLeft: d('isoKneeExtensionLeft'),
      isoKneeFlexionRight: d('isoKneeFlexionRight'), isoKneeFlexionLeft: d('isoKneeFlexionLeft'),
    );
  }

  Json toJson() => {
        'bloodPressure': bloodPressure, 'restingHeartRate': restingHeartRate, 'oxygenSaturation': oxygenSaturation,
        'gripRight': gripRight, 'gripLeft': gripLeft,
        'posteriorChainRight': posteriorChainRight, 'posteriorChainLeft': posteriorChainLeft,
        'kneeExtensionRight': kneeExtensionRight, 'kneeExtensionLeft': kneeExtensionLeft,
        'kneeFlexionRight': kneeFlexionRight, 'kneeFlexionLeft': kneeFlexionLeft,
        'sitReachRight': sitReachRight, 'sitReachLeft': sitReachLeft,
        'shoulderFlexRight': shoulderFlexRight, 'shoulderFlexLeft': shoulderFlexLeft,
        'kneeFlexionScoreRight': kneeFlexionScoreRight, 'kneeFlexionScoreLeft': kneeFlexionScoreLeft,
        'squatPlantar': squatPlantar, 'squatKnee': squatKnee, 'squatLumbar': squatLumbar, 'squatScapular': squatScapular,
        'vo2Max': vo2Max, 'maxHeartRate': maxHeartRate, 'maxSpeed': maxSpeed, 'recoveryHeartRate': recoveryHeartRate,
        'vo2Notes': vo2Notes, 'parecerGeral': parecerGeral, 'direcionamento': direcionamento,
        'isoDeadliftRight': isoDeadliftRight, 'isoDeadliftLeft': isoDeadliftLeft,
        'isoKneeExtensionRight': isoKneeExtensionRight, 'isoKneeExtensionLeft': isoKneeExtensionLeft,
        'isoKneeFlexionRight': isoKneeFlexionRight, 'isoKneeFlexionLeft': isoKneeFlexionLeft,
      };
}

typedef PhysicalInput = PhysicalView;

class CreateAvaliacaoRequest {
  const CreateAvaliacaoRequest({
    required this.ownerId,
    this.objetivo,
    this.contraindicacaoMedica = false,
    this.tratamentoMedicoRecente = false,
    this.cirurgias,
    this.observacoesGeraisSaude,
    this.assessedAt,
    this.patologias = const [],
    this.medicamentos = const [],
    this.dores = const [],
    this.vo2Stages = const [],
    this.composition,
    this.readiness,
    this.physical,
    this.presencial,
  });

  final String ownerId;
  final String? objetivo;
  final bool contraindicacaoMedica, tratamentoMedicoRecente;
  final String? cirurgias, observacoesGeraisSaude;
  final DateTime? assessedAt;
  final List<String> patologias;
  final List<MedicamentoInput> medicamentos;
  final List<DorInput> dores;
  final List<Vo2StageInput> vo2Stages;
  final CompositionInput? composition;
  final ReadinessInput? readiness;
  final PhysicalInput? physical;
  final PresencialInput? presencial;

  Json toJson() => {
        'ownerId': ownerId,
        'objetivo': objetivo,
        'contraindicacaoMedica': contraindicacaoMedica,
        'tratamentoMedicoRecente': tratamentoMedicoRecente,
        'cirurgias': cirurgias,
        'observacoesGeraisSaude': observacoesGeraisSaude,
        'assessedAt': assessedAt?.toUtc().toIso8601String(),
        'patologias': patologias,
        'medicamentos': [for (final m in medicamentos) m.toJson()],
        'dores': [for (final d in dores) d.toJson()],
        'vo2Stages': [for (final v in vo2Stages) v.toJson()],
        'composition': composition?.toJson(),
        'readiness': readiness?.toJson(),
        'physical': physical?.toJson(),
        'presencial': presencial?.toJson(),
      };
}

class UpdateAvaliacaoRequest {
  const UpdateAvaliacaoRequest({
    required this.expectedVersion,
    this.objetivo,
    this.contraindicacaoMedica = false,
    this.tratamentoMedicoRecente = false,
    this.cirurgias,
    this.observacoesGeraisSaude,
    this.assessedAt,
    this.patologias = const [],
    this.medicamentos = const [],
    this.dores = const [],
    this.vo2Stages = const [],
    this.composition,
    this.readiness,
    this.physical,
    this.finalize = false,
    this.photoEstimateConsent,
    this.presencial,
  });

  final int expectedVersion;
  final String? objetivo;
  final bool contraindicacaoMedica, tratamentoMedicoRecente;
  final String? cirurgias, observacoesGeraisSaude;
  final DateTime? assessedAt;
  final List<String> patologias;
  final List<MedicamentoInput> medicamentos;
  final List<DorInput> dores;
  final List<Vo2StageInput> vo2Stages;
  final CompositionInput? composition;
  final ReadinessInput? readiness;
  final PhysicalInput? physical;

  /// Autoavaliação: sai do rascunho e entra no histórico.
  final bool finalize;

  /// Versão do texto de consentimento aceito para a estimativa pela foto (BETA).
  final String? photoEstimateConsent;
  final PresencialInput? presencial;

  Json toJson() => {
        'expectedVersion': expectedVersion,
        'objetivo': objetivo,
        'contraindicacaoMedica': contraindicacaoMedica,
        'tratamentoMedicoRecente': tratamentoMedicoRecente,
        'cirurgias': cirurgias,
        'observacoesGeraisSaude': observacoesGeraisSaude,
        'assessedAt': assessedAt?.toUtc().toIso8601String(),
        'patologias': patologias,
        'medicamentos': [for (final m in medicamentos) m.toJson()],
        'dores': [for (final d in dores) d.toJson()],
        'vo2Stages': [for (final v in vo2Stages) v.toJson()],
        'composition': composition?.toJson(),
        'readiness': readiness?.toJson(),
        'physical': physical?.toJson(),
        'finalize': finalize,
        'photoEstimateConsent': photoEstimateConsent,
        'presencial': presencial?.toJson(),
      };
}

class AvaliacaoComentario {
  const AvaliacaoComentario(this.id, this.authorId, this.authorName, this.authorRole, this.text, this.createdAt);
  final String id, authorId, authorName, authorRole, text;
  final DateTime createdAt;
  factory AvaliacaoComentario.fromJson(Json j) => AvaliacaoComentario(j['id'] as String, j['authorId'] as String,
      j['authorName'] as String, j['authorRole'] as String, j['text'] as String, parseInstant(j['createdAt']));
}

/// Faixa da estimativa pela foto (BETA): só referência, nunca entra nas séries.
class PhotoEstimate {
  const PhotoEstimate(this.min, this.max, this.provider, this.model);
  final double min, max;
  final String provider, model;
  factory PhotoEstimate.fromJson(Json j) =>
      PhotoEstimate(jsonDouble(j['min']) ?? 0, jsonDouble(j['max']) ?? 0, j['provider'] as String, j['model'] as String);
}

/// Foto anexada. [url] é assinada e temporária: serve para exibir agora, não para guardar.
class AvaliacaoFoto {
  const AvaliacaoFoto(this.id, this.grupo, this.legenda, this.url, this.sortOrder);
  final String id, grupo;
  final String? legenda, url;
  final int sortOrder;
  factory AvaliacaoFoto.fromJson(Json j) => AvaliacaoFoto(j['id'] as String, j['grupo'] as String,
      j['legenda'] as String?, j['url'] as String?, _int(j['sortOrder']) ?? 0);
}

String _roleLabel(String role) => switch (role.toLowerCase()) {
      'personal' => 'Personal',
      'nutritionist' => 'Nutricionista',
      'manager' => 'Gestor',
      'student' => 'Aluno',
      _ => role,
    };

class Avaliacao {
  const Avaliacao({
    required this.id,
    required this.version,
    required this.ownerId,
    required this.createdById,
    required this.createdByName,
    this.objetivo,
    this.contraindicacaoMedica = false,
    this.tratamentoMedicoRecente = false,
    this.cirurgias,
    this.observacoesGeraisSaude,
    required this.assessedAt,
    this.patologias = const [],
    this.medicamentos = const [],
    this.dores = const [],
    this.vo2Stages = const [],
    this.composition,
    this.readiness,
    this.physical,
    this.fotos = const [],
    this.createdByRole = '',
    this.createdAt,
    this.lastModifiedAt,
    this.canEdit = false,
    this.origem = 'presencial',
    this.status = 'finalizada',
    this.draftData,
    this.comentarios,
    this.photoEstimateAvailable = false,
    this.photoEstimate,
    this.presencial,
  });

  final String id;
  final int version;
  final String ownerId, createdById, createdByName;
  final String? objetivo;
  final bool contraindicacaoMedica, tratamentoMedicoRecente;
  final String? cirurgias, observacoesGeraisSaude;
  final DateTime assessedAt;
  final List<String> patologias;
  final List<MedicamentoView> medicamentos;
  final List<DorView> dores;
  final List<Vo2StageView> vo2Stages;
  final CompositionView? composition;
  final ReadinessView? readiness;
  final PhysicalView? physical;
  final List<AvaliacaoFoto> fotos;
  final String createdByRole;
  final DateTime? createdAt, lastModifiedAt;
  final bool canEdit;
  final String origem, status;
  final String? draftData;
  final List<AvaliacaoComentario>? comentarios;
  final bool photoEstimateAvailable;
  final PhotoEstimate? photoEstimate;
  final PresencialView? presencial;

  String get createdByLabel => 'Criada por $createdByName · ${_roleLabel(createdByRole)}';
  bool get isSelfAssessment => origem == 'autoavaliacao';

  factory Avaliacao.fromJson(Json j) => Avaliacao(
        id: j['id'] as String,
        version: _int(j['version']) ?? 0,
        ownerId: j['ownerId'] as String,
        createdById: j['createdById'] as String,
        createdByName: j['createdByName'] as String? ?? '',
        objetivo: j['objetivo'] as String?,
        contraindicacaoMedica: j['contraindicacaoMedica'] as bool? ?? false,
        tratamentoMedicoRecente: j['tratamentoMedicoRecente'] as bool? ?? false,
        cirurgias: j['cirurgias'] as String?,
        observacoesGeraisSaude: j['observacoesGeraisSaude'] as String?,
        assessedAt: parseInstant(j['assessedAt']),
        patologias: _strings(j['patologias']),
        medicamentos: jsonList(j['medicamentos'], MedicamentoView.fromJson),
        dores: jsonList(j['dores'], DorView.fromJson),
        vo2Stages: jsonList(j['vo2Stages'], Vo2StageView.fromJson),
        composition: j['composition'] == null ? null : CompositionView.fromJson(j['composition'] as Json),
        readiness: j['readiness'] == null ? null : ReadinessView.fromJson(j['readiness'] as Json),
        physical: j['physical'] == null ? null : PhysicalView.fromJson(j['physical'] as Json),
        fotos: jsonList(j['fotos'], AvaliacaoFoto.fromJson),
        createdByRole: j['createdByRole'] as String? ?? '',
        createdAt: parseInstantOrNull(j['createdAt']),
        lastModifiedAt: parseInstantOrNull(j['lastModifiedAt']),
        canEdit: j['canEdit'] as bool? ?? false,
        origem: j['origem'] as String? ?? 'presencial',
        status: j['status'] as String? ?? 'finalizada',
        draftData: j['draftData'] as String?,
        comentarios: j['comentarios'] == null ? null : jsonList(j['comentarios'], AvaliacaoComentario.fromJson),
        photoEstimateAvailable: j['photoEstimateAvailable'] as bool? ?? false,
        photoEstimate: j['photoEstimate'] == null ? null : PhotoEstimate.fromJson(j['photoEstimate'] as Json),
        presencial: j['presencial'] == null ? null : PresencialView.fromJson(j['presencial'] as Json),
      );
}

class AvaliacaoSummary {
  const AvaliacaoSummary({
    required this.id,
    required this.version,
    required this.assessedAt,
    this.objetivo,
    required this.createdByName,
    this.fotoCount = 0,
    this.createdByRole = '',
    this.createdAt,
    this.lastModifiedAt,
    this.canEdit = false,
    this.origem = 'presencial',
  });

  final String id;
  final int version;
  final DateTime assessedAt;
  final String? objetivo;
  final String createdByName;
  final int fotoCount;
  final String createdByRole;
  final DateTime? createdAt, lastModifiedAt;
  final bool canEdit;
  final String origem;

  bool get isSelfAssessment => origem == 'autoavaliacao';
  String get createdByLabel => 'Criada por $createdByName · ${_roleLabel(createdByRole)}';

  factory AvaliacaoSummary.fromJson(Json j) => AvaliacaoSummary(
        id: j['id'] as String,
        version: _int(j['version']) ?? 0,
        assessedAt: parseInstant(j['assessedAt']),
        objetivo: j['objetivo'] as String?,
        createdByName: j['createdByName'] as String? ?? '',
        fotoCount: _int(j['fotoCount']) ?? 0,
        createdByRole: j['createdByRole'] as String? ?? '',
        createdAt: parseInstantOrNull(j['createdAt']),
        lastModifiedAt: parseInstantOrNull(j['lastModifiedAt']),
        canEdit: j['canEdit'] as bool? ?? false,
        origem: j['origem'] as String? ?? 'presencial',
      );
}

/// Lista fixa de patologias (valor guardado, rótulo exibido): checkboxes na avaliação.
const List<({String value, String label})> kPatologias = [
  (value: 'Hipertensão', label: 'Hipertensão'),
  (value: 'Diabetes tipo 1', label: 'Diabetes tipo 1'),
  (value: 'Diabetes tipo 2', label: 'Diabetes tipo 2'),
  (value: 'Dislipidemia', label: 'Dislipidemia'),
  (value: 'Doença cardiovascular', label: 'Doença cardiovascular'),
  (value: 'Arritmia', label: 'Arritmia'),
  (value: 'Asma / DPOC', label: 'Asma / DPOC'),
  (value: 'Problema articular / osteoartrite', label: 'Problema articular'),
  (value: 'Osteoporose / osteopenia', label: 'Osteoporose'),
  (value: 'Hérnia de disco', label: 'Hérnia de disco'),
  (value: 'Hipotireoidismo / hipertireoidismo', label: 'Tireoide'),
  (value: 'Ansiedade / depressão', label: 'Ansiedade / depressão'),
  (value: 'Enxaqueca / cefaleia', label: 'Enxaqueca'),
  (value: 'Síndrome metabólica', label: 'S. metabólica'),
  (value: 'Obesidade', label: 'Obesidade'),
  (value: 'Outra', label: 'Outra (ver obs.)'),
];

// ───────────── Presencial por seções (PROMPT 8) ─────────────

class DobraInput {
  const DobraInput(this.site, this.first, this.second, this.third);
  final String site;
  final double first;
  final double? second, third;
  Json toJson() => {'site': site, 'first': first, 'second': second, 'third': third};
}

class TesteInput {
  const TesteInput(this.tipo, this.valores, [this.texto]);
  final String tipo;
  final Map<String, double?> valores;
  final String? texto;
  Json toJson() => {'tipo': tipo, 'valores': valores, 'texto': texto};
}

class PresencialInput {
  const PresencialInput({
    required this.secoes,
    required this.secoesPuladas,
    this.predefinicao,
    required this.metas,
    this.recado,
    this.proximaAvaliacaoEm,
    this.metodo,
    this.densidade,
    this.bodyFatInformado,
    required this.dobras,
    required this.testes,
    this.dadosClinicos,
  });

  final List<String> secoes, secoesPuladas;
  final String? predefinicao;
  final List<String> metas;
  final String? recado;

  /// `DateOnly`.
  final DateTime? proximaAvaliacaoEm;
  final String? metodo, densidade;
  final double? bodyFatInformado;
  final List<DobraInput> dobras;
  final List<TesteInput> testes;

  /// Documento clínico (JSON livre).
  final Map<String, dynamic>? dadosClinicos;

  Json toJson() => {
        'secoes': secoes,
        'secoesPuladas': secoesPuladas,
        'predefinicao': predefinicao,
        'metas': metas,
        'recado': recado,
        'proximaAvaliacaoEm': proximaAvaliacaoEm == null ? null : formatDateOnly(proximaAvaliacaoEm!),
        'metodo': metodo,
        'densidade': densidade,
        'bodyFatInformado': bodyFatInformado,
        'dobras': [for (final d in dobras) d.toJson()],
        'testes': [for (final t in testes) t.toJson()],
        'dadosClinicos': dadosClinicos,
      };
}

class PresencialPreviewRequest {
  const PresencialPreviewRequest(
      this.ownerId, this.composition, this.physical, this.patologias, this.medicamentos, this.presencial);
  final String ownerId;
  final CompositionInput? composition;
  final PhysicalInput? physical;
  final List<String> patologias;
  final List<MedicamentoInput> medicamentos;
  final PresencialInput presencial;

  Json toJson() => {
        'ownerId': ownerId,
        'composition': composition?.toJson(),
        'physical': physical?.toJson(),
        'patologias': patologias,
        'medicamentos': [for (final m in medicamentos) m.toJson()],
        'presencial': presencial.toJson(),
      };
}

/// Quem é avaliado (vem do cálculo da API: nome, sexo M/F, idade, estatura do perfil).
class AvaliadoView {
  const AvaliadoView(this.nome, this.sexo, this.idade, this.altura);
  final String nome;
  final String? sexo;
  final int? idade;
  final double? altura;
  factory AvaliadoView.fromJson(Json j) =>
      AvaliadoView(j['nome'] as String? ?? '', j['sexo'] as String?, _int(j['idade']), jsonDouble(j['altura']));
}

class PresencialPreview {
  const PresencialPreview(this.composition, this.presencial, [this.avaliado]);
  final CompositionView? composition;
  final PresencialView? presencial;
  final AvaliadoView? avaliado;
  factory PresencialPreview.fromJson(Json j) => PresencialPreview(
        j['composition'] == null ? null : CompositionView.fromJson(j['composition'] as Json),
        j['presencial'] == null ? null : PresencialView.fromJson(j['presencial'] as Json),
        j['avaliado'] == null ? null : AvaliadoView.fromJson(j['avaliado'] as Json),
      );
}

class DobraView {
  const DobraView(this.site, this.first, this.second, this.third, this.valor, this.pedeTerceira);
  final String site;
  final double first;
  final double? second, third, valor;
  final bool pedeTerceira;
  factory DobraView.fromJson(Json j) => DobraView(j['site'] as String, jsonDouble(j['first']) ?? 0,
      jsonDouble(j['second']), jsonDouble(j['third']), jsonDouble(j['valor']), j['pedeTerceira'] as bool? ?? false);
}

/// Percentil interpolado ([valor] nulo fora dos pontos publicados); [rotulo] "62", "< 20" ou "> 90".
class PercentilView {
  const PercentilView(this.valor, this.rotulo, this.fonte, this.populacao);
  final double? valor;
  final String rotulo, fonte, populacao;
  factory PercentilView.fromJson(Json j) => PercentilView(jsonDouble(j['valor']), j['rotulo'] as String? ?? '',
      j['fonte'] as String? ?? '', j['populacao'] as String? ?? '');
}

/// [percentil]: só nos testes que estimam VO₂, quando há referência para o sexo e a idade.
class TesteView {
  const TesteView(this.id, this.tipo, this.valores, this.resultado, this.classificacao, [this.percentil]);
  final String id, tipo;

  /// O `JsonElement` dos valores (normalmente um objeto).
  final Object? valores;
  final double? resultado;
  final String? classificacao;
  final PercentilView? percentil;

  /// Um valor numérico guardado do teste (ex.: "segundos").
  double? valor(String key) => switch (valores) {
        final Map<String, dynamic> m when m[key] is num => (m[key] as num).toDouble(),
        _ => null,
      };

  String? get texto => switch (valores) {
        final Map<String, dynamic> m when m['texto'] is String => m['texto'] as String,
        _ => null,
      };

  factory TesteView.fromJson(Json j) => TesteView(j['id'] as String, j['tipo'] as String, j['valores'],
      jsonDouble(j['resultado']), j['classificacao'] as String?,
      j['percentil'] == null ? null : PercentilView.fromJson(j['percentil'] as Json));
}

class LiberacaoView {
  const LiberacaoView(this.nivel, this.titulo, this.detalhe);
  final String nivel, titulo, detalhe;
  factory LiberacaoView.fromJson(Json j) =>
      LiberacaoView(j['nivel'] as String, j['titulo'] as String, j['detalhe'] as String);
}

class FaixaFcView {
  const FaixaFcView(this.de, this.ate);
  final int de, ate;
  factory FaixaFcView.fromJson(Json j) => FaixaFcView(_int(j['de']) ?? 0, _int(j['ate']) ?? 0);
}

class TrainingPaceView {
  const TrainingPaceView(this.name, this.fastSecondsPerKm, this.slowSecondsPerKm);
  final String name;
  final int fastSecondsPerKm, slowSecondsPerKm;
  factory TrainingPaceView.fromJson(Json j) =>
      TrainingPaceView(j['name'] as String, _int(j['fastSecondsPerKm']) ?? 0, _int(j['slowSecondsPerKm']) ?? 0);
}

class RacePredictionView {
  const RacePredictionView(this.name, this.meters, this.seconds, this.paceSecondsPerKm);
  final String name;
  final int meters, seconds, paceSecondsPerKm;
  factory RacePredictionView.fromJson(Json j) => RacePredictionView(
      j['name'] as String, _int(j['meters']) ?? 0, _int(j['seconds']) ?? 0, _int(j['paceSecondsPerKm']) ?? 0);
}

class CorridaView {
  const CorridaView(this.paceSegundosKm, this.vo2, this.paces, this.previsoes);
  final int paceSegundosKm;
  final double vo2;
  final List<TrainingPaceView> paces;
  final List<RacePredictionView> previsoes;
  factory CorridaView.fromJson(Json j) => CorridaView(_int(j['paceSegundosKm']) ?? 0, jsonDouble(j['vo2']) ?? 0,
      jsonList(j['paces'], TrainingPaceView.fromJson), jsonList(j['previsoes'], RacePredictionView.fromJson));
}

class PresencialView {
  const PresencialView({
    this.secoes = const [],
    this.secoesPuladas = const [],
    this.predefinicao,
    this.metas = const [],
    this.recado,
    this.proximaAvaliacaoEm,
    this.protocoloIndicado,
    this.zonaGordura,
    this.dobras = const [],
    this.testes = const [],
    this.dadosClinicos,
    this.liberacao,
    this.riscosAutomaticos = const [],
    this.pressaoSistolica,
    this.pressaoDiastolica,
    this.pressaoClasse,
    this.fcMaxima,
    this.zonasFc = const [],
    this.betabloqueador = false,
    this.corrida3000,
    this.sexo,
  });

  final List<String> secoes, secoesPuladas;
  final String? predefinicao;
  final List<String> metas;
  final String? recado;
  final DateTime? proximaAvaliacaoEm;
  final String? protocoloIndicado, zonaGordura;
  final List<DobraView> dobras;
  final List<TesteView> testes;

  /// O `JsonElement` do documento clínico (normalmente um objeto).
  final Object? dadosClinicos;
  final LiberacaoView? liberacao;
  final List<String> riscosAutomaticos;
  final double? pressaoSistolica, pressaoDiastolica;
  final String? pressaoClasse;
  final int? fcMaxima;
  final List<FaixaFcView> zonasFc;
  final bool betabloqueador;
  final CorridaView? corrida3000;
  final String? sexo;

  TesteView? teste(String tipo) {
    for (final t in testes) {
      if (t.tipo == tipo) return t;
    }
    return null;
  }

  factory PresencialView.fromJson(Json j) => PresencialView(
        secoes: _strings(j['secoes']),
        secoesPuladas: _strings(j['secoesPuladas']),
        predefinicao: j['predefinicao'] as String?,
        metas: _strings(j['metas']),
        recado: j['recado'] as String?,
        proximaAvaliacaoEm: parseDateOnly(j['proximaAvaliacaoEm']),
        protocoloIndicado: j['protocoloIndicado'] as String?,
        zonaGordura: j['zonaGordura'] as String?,
        dobras: jsonList(j['dobras'], DobraView.fromJson),
        testes: jsonList(j['testes'], TesteView.fromJson),
        dadosClinicos: j['dadosClinicos'],
        liberacao: j['liberacao'] == null ? null : LiberacaoView.fromJson(j['liberacao'] as Json),
        riscosAutomaticos: _strings(j['riscosAutomaticos']),
        pressaoSistolica: jsonDouble(j['pressaoSistolica']),
        pressaoDiastolica: jsonDouble(j['pressaoDiastolica']),
        pressaoClasse: j['pressaoClasse'] as String?,
        fcMaxima: _int(j['fcMaxima']),
        zonasFc: jsonList(j['zonasFc'], FaixaFcView.fromJson),
        betabloqueador: j['betabloqueador'] as bool? ?? false,
        corrida3000: j['corrida3000'] == null ? null : CorridaView.fromJson(j['corrida3000'] as Json),
        sexo: j['sexo'] as String?,
      );
}
