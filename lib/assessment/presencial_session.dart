import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../app/format.dart';
import '../training/training_models.dart' show roundHalfAway;
import 'assessment_models.dart';
import 'presencial_catalog.dart';

// `PresencialSession.cs`: rascunho da avaliação presencial, estado vivo da tela e a montagem
// dos pedidos à API. O `PresencialPart.cs` (componente que se redesenha a cada mudança da
// sessão) vira o [PresencialScope]: quem lê a sessão por ele é reconstruído a cada mudança.

List<String> _strList(Object? v) => [for (final x in (v as List?) ?? const []) if (x is String) x];
double? _num(Object? v) => v is num ? v.toDouble() : null;
int? _intOf(Object? v) => v is num ? v.toInt() : null;
Map<String, String> _strMap(Object? v) => {
      for (final e in ((v as Map?) ?? const {}).entries)
        if (e.value is String) e.key as String: e.value as String,
    };

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// Tudo o que o profissional preencheu. Vai inteiro para o rascunho da API (`DraftData`) a
/// cada campo, e é daqui que saem o cálculo ao vivo e a finalização. Números ficam em [num],
/// com as chaves do protótipo (peso, sf_tr_1, m_cintura…). O JSON é o mesmo do APP
/// (camelCase), para um rascunho aberto no site continuar no app e vice-versa.
class PresencialDraft {
  int version = 1;
  List<String> sel = [];
  String? preset;
  String? step;
  Map<String, double?> num = {};

  // Saúde e histórico
  String? obj, objOutro, treino, status, parado;
  int? freq;
  List<String> modal = [];
  String? modalOutra;
  List<String> mudou = [];
  List<bool> parq = List.filled(7, false);
  bool parqOpen = false;
  String? atestado;
  List<String> risk = [];
  List<String> riskFam = [];
  String? riskOutro;
  List<String> conds = [];
  String? condOutra;
  List<String> meds = [];
  Map<String, String> medNome = {};

  /// Ponto do mapa → "dor" (dor agora) ou "antiga".
  Map<String, String> lesoes = {};
  Map<String, int> eva = {};
  Map<String, String> dorObs = {};
  String? sono;
  int? estresse;
  String? trab, fuma, fumaHa, fumaQt, alcool;
  bool alimOpen = false;
  int? alimRef;
  String? alimAgua;
  List<String> alimRestr = [];
  List<String> alimSup = [];
  String? alimIntest;

  // Hoje
  List<String> hoje = [];
  String? sente;
  bool pa2 = false;

  // Composição e medidas
  String? method;
  String dens = 'Siri';
  bool bia = false;
  String ext = 'DEXA';
  bool lados = true;

  // Fotos e postura
  bool grade = true;
  Map<String, String> mob = {};
  List<String> squat = [];
  List<String> post = [];

  // Força e cardio
  String pushMod = 'completa';
  String? rmEx, cardio;

  // Resultado
  List<String> metas = [];
  String? recado;
  int? proxSemanas;

  Map<String, dynamic> toJson() => {
        'version': version, 'sel': sel, 'preset': preset, 'step': step, 'num': num,
        'obj': obj, 'objOutro': objOutro, 'treino': treino, 'status': status, 'parado': parado, 'freq': freq,
        'modal': modal, 'modalOutra': modalOutra, 'mudou': mudou, 'parq': parq, 'parqOpen': parqOpen,
        'atestado': atestado, 'risk': risk, 'riskFam': riskFam, 'riskOutro': riskOutro, 'conds': conds,
        'condOutra': condOutra, 'meds': meds, 'medNome': medNome, 'lesoes': lesoes, 'eva': eva, 'dorObs': dorObs,
        'sono': sono, 'estresse': estresse, 'trab': trab, 'fuma': fuma, 'fumaHa': fumaHa, 'fumaQt': fumaQt,
        'alcool': alcool, 'alimOpen': alimOpen, 'alimRef': alimRef, 'alimAgua': alimAgua, 'alimRestr': alimRestr,
        'alimSup': alimSup, 'alimIntest': alimIntest,
        'hoje': hoje, 'sente': sente, 'pa2': pa2,
        'method': method, 'dens': dens, 'bia': bia, 'ext': ext, 'lados': lados,
        'grade': grade, 'mob': mob, 'squat': squat, 'post': post,
        'pushMod': pushMod, 'rmEx': rmEx, 'cardio': cardio,
        'metas': metas, 'recado': recado, 'proxSemanas': proxSemanas,
      };

  String serialize() => jsonEncode(toJson());

  /// O APP lê com `JsonSerializerDefaults.Web` (sem diferenciar maiúsculas); aqui as chaves
  /// são as camelCase que ele grava. JSON quebrado ou de outro formato = sem rascunho.
  static PresencialDraft? tryParse(String? json) {
    if (json == null || json.trim().isEmpty) return null;
    try {
      final j = jsonDecode(json);
      if (j is! Map<String, dynamic>) return null;
      final d = PresencialDraft()
        ..version = _intOf(j['version']) ?? 1
        ..sel = _strList(j['sel'])
        ..preset = j['preset'] as String?
        ..step = j['step'] as String?
        ..num = {for (final e in ((j['num'] as Map?) ?? const {}).entries) e.key as String: _num(e.value)}
        ..obj = j['obj'] as String?
        ..objOutro = j['objOutro'] as String?
        ..treino = j['treino'] as String?
        ..status = j['status'] as String?
        ..parado = j['parado'] as String?
        ..freq = _intOf(j['freq'])
        ..modal = _strList(j['modal'])
        ..modalOutra = j['modalOutra'] as String?
        ..mudou = _strList(j['mudou'])
        ..parqOpen = j['parqOpen'] as bool? ?? false
        ..atestado = j['atestado'] as String?
        ..risk = _strList(j['risk'])
        ..riskFam = _strList(j['riskFam'])
        ..riskOutro = j['riskOutro'] as String?
        ..conds = _strList(j['conds'])
        ..condOutra = j['condOutra'] as String?
        ..meds = _strList(j['meds'])
        ..medNome = _strMap(j['medNome'])
        ..lesoes = _strMap(j['lesoes'])
        ..eva = {
          for (final e in ((j['eva'] as Map?) ?? const {}).entries)
            if (_intOf(e.value) case final int v) e.key as String: v,
        }
        ..dorObs = _strMap(j['dorObs'])
        ..sono = j['sono'] as String?
        ..estresse = _intOf(j['estresse'])
        ..trab = j['trab'] as String?
        ..fuma = j['fuma'] as String?
        ..fumaHa = j['fumaHa'] as String?
        ..fumaQt = j['fumaQt'] as String?
        ..alcool = j['alcool'] as String?
        ..alimOpen = j['alimOpen'] as bool? ?? false
        ..alimRef = _intOf(j['alimRef'])
        ..alimAgua = j['alimAgua'] as String?
        ..alimRestr = _strList(j['alimRestr'])
        ..alimSup = _strList(j['alimSup'])
        ..alimIntest = j['alimIntest'] as String?
        ..hoje = _strList(j['hoje'])
        ..sente = j['sente'] as String?
        ..pa2 = j['pa2'] as bool? ?? false
        ..method = j['method'] as String?
        ..dens = j['dens'] as String? ?? 'Siri'
        ..bia = j['bia'] as bool? ?? false
        ..ext = j['ext'] as String? ?? 'DEXA'
        ..lados = j['lados'] as bool? ?? true
        ..grade = j['grade'] as bool? ?? true
        ..mob = _strMap(j['mob'])
        ..squat = _strList(j['squat'])
        ..post = _strList(j['post'])
        ..pushMod = j['pushMod'] as String? ?? 'completa'
        ..rmEx = j['rmEx'] as String?
        ..cardio = j['cardio'] as String?
        ..metas = _strList(j['metas'])
        ..recado = j['recado'] as String?
        ..proxSemanas = _intOf(j['proxSemanas']);
      // `bool[7]` do C#: um array menor completa com falso, um maior é cortado.
      final parq = (j['parq'] as List?) ?? const [];
      d.parq = [for (var i = 0; i < 7; i++) i < parq.length && parq[i] == true];
      return d;
    } catch (_) {
      return null;
    }
  }
}

/// Rótulo, unidade e casas de um campo do teclado.
class FieldMeta {
  const FieldMeta(this.label, this.unit, this.decimals);
  final String label, unit;
  final int decimals;
}

/// Estado vivo da tela: rascunho, avaliação anterior, campo ativo do teclado e a ordem de
/// avanço da seção. [edit] = dado novo (salvar + recalcular, via [onEdit]); [refresh] = só
/// redesenhar. Os dois avisam os ouvintes (o [PresencialScope]).
class PresencialSession extends ChangeNotifier {
  PresencialDraft draft = PresencialDraft();
  AvaliadoView avaliado = const AvaliadoView('aluno', null, null, null);
  String professionalName = '';
  String role = 'personal';

  /// Última presencial finalizada (comparação, "Igual a", últimos valores).
  Avaliacao? last;
  PresencialPreview? preview;
  bool desktop = false;

  /// Dia da avaliação: hoje na criação; o dia dela ao ver ou editar uma já salva.
  DateTime date = _today();

  /// Chamado em todo [edit] (o `Changed(true)` do APP): a tela salva o rascunho e recalcula.
  VoidCallback? onEdit;

  bool get re => last != null;
  String? get lastDate => last == null ? null : fmtDayMonth(last!.assessedAt);
  String get firstName {
    final parts = avaliado.nome.split(' ').where((p) => p.isNotEmpty);
    return parts.isEmpty ? avaliado.nome : parts.first;
  }

  int? get age => avaliado.idade;
  String? get sex => avaliado.sexo;
  double? get height => numOf('altura') ?? avaliado.altura;
  bool get beta => draft.meds.contains('Betabloqueador');

  void edit() {
    onEdit?.call();
    notifyListeners();
  }

  void refresh() => notifyListeners();

  // ───────────── Números e teclado ─────────────

  /// `Num(key)` do APP (`num` é palavra reservada em Dart).
  double? numOf(String key) => draft.num[key];

  void setNum(String key, double? value) {
    if (value == null) {
      draft.num.remove(key);
    } else {
      draft.num[key] = value;
    }
  }

  final Map<String, FieldMeta> meta = {};
  String? _activeKey;
  String _buffer = '';
  String? currentSection;

  String? get activeKey => _activeKey;
  String get buffer => _buffer;
  FieldMeta? get activeMeta => _activeKey == null ? null : meta[_activeKey];

  void activate(String key) {
    if (_activeKey != null && _activeKey != key) _commit();
    _activeKey = key;
    final v = numOf(key);
    _buffer = v == null ? '' : format(v, meta[key]?.decimals ?? 1);
    refresh();
  }

  void close() {
    _commit();
    _activeKey = null;
    _buffer = '';
    refresh();
  }

  static bool _isDigit(String k) => k.length == 1 && k.codeUnitAt(0) >= 0x30 && k.codeUnitAt(0) <= 0x39;

  /// Uma tecla do teclado (da tela ou físico): 0–9, ",", "⌫", "C", "OK", "X".
  void key(String k) {
    if (_activeKey == null) {
      // Teclado físico sem campo ativo: um número começa pelo primeiro vazio da seção.
      final first = _firstEmpty();
      if (_isDigit(k) && first != null) {
        activate(first);
        key(k);
      }
      return;
    }

    final m = activeMeta ?? const FieldMeta('', '', 1);
    switch (k) {
      case 'OK':
        _commit();
        advance();
        return;
      case 'X':
        close();
        return;
      case 'C':
        _buffer = '';
      case '⌫':
        if (_buffer.isNotEmpty) _buffer = _buffer.substring(0, _buffer.length - 1);
      case ',':
        if (m.decimals > 0 && !_buffer.contains(',')) _buffer = '${_buffer.isEmpty ? '0' : _buffer},';
      default:
        if (!_isDigit(k) || _buffer.length >= 6) return;
        _buffer += k;
        // Campo de 1 casa avança sozinho ao digitar a decimal (dobras, medidas, peso).
        if (m.decimals == 1 && _buffer.contains(',') && _buffer.split(',')[1].length == 1) {
          _commit();
          advance();
          return;
        }
    }
    refresh();
  }

  void _commit() {
    final key = _activeKey;
    if (key == null) return;
    var text = _buffer.replaceAll(',', '.');
    if (text.endsWith('.')) text = text.substring(0, text.length - 1); // "12," vale 12, como no decimal.TryParse
    final value = double.tryParse(text);
    if (value != numOf(key)) {
      setNum(key, value);
      edit();
    }
  }

  /// Vai para o próximo campo vazio da seção (depois do atual; senão, do começo).
  void advance() {
    final order = PresencialFields.order(this, currentSection);
    final index = _activeKey == null ? -1 : order.indexOf(_activeKey!);
    String? next;
    for (final k in order.skip(index + 1)) {
      if (numOf(k) == null) {
        next = k;
        break;
      }
    }
    if (next == null) {
      for (final k in order.take(index < 0 ? 0 : index)) {
        if (numOf(k) == null) {
          next = k;
          break;
        }
      }
    }
    _activeKey = next;
    _buffer = '';
    refresh();
  }

  String? _firstEmpty() {
    for (final k in PresencialFields.order(this, currentSection)) {
      if (numOf(k) == null) return k;
    }
    return null;
  }

  /// `value.ToString("0" | "0.#", pt-BR)`: sem casa ou até 1 casa, com vírgula.
  static String format(double value, int decimals) {
    if (decimals == 0) return roundHalfAway(value).toInt().toString();
    final r = roundHalfAway(value, 1);
    return r == r.truncateToDouble() ? r.toInt().toString() : r.toStringAsFixed(1).replaceAll('.', ',');
  }

  // ───────────── Avaliação anterior ─────────────

  Map<String, double?>? _lastValues;

  /// Valor da última presencial para a chave do campo (para o "última" e o "!").
  double? lastValue(String key) => (_lastValues ??= PresencialFields.lastValues(last))[key];

  void resetLast() => _lastValues = null;

  /// Diferença grande para a última: tronco > 4 cm, membros > 3 cm, peso > 3 kg, dobra > 30%.
  bool bigChange(String key) {
    final now = numOf(key), prev = lastValue(key);
    if (now == null || prev == null) return false;
    if (key == 'peso') return (now - prev).abs() > 3;
    if (key.startsWith('sf_')) return prev > 0 && (now - prev).abs() / prev > 0.3;
    if (key.startsWith('m_')) {
      for (final m in PresencialCatalog.measures) {
        if ('m_${m.key}' == key) return (now - prev).abs() > (m.trunk ? 4 : 3);
      }
    }
    return false;
  }

  // ───────────── Seções ─────────────

  List<String> get selected => [
        for (final s in PresencialCatalog.sections)
          if (draft.sel.contains(s.key)) s.key,
      ];

  bool hasData(String section) => PresencialFields.hasData(this, section);

  /// Lados D × E com 1,5 cm ou mais de diferença.
  List<({String name, double diff})> asymmetries() => [
        for (final m in PresencialCatalog.measures)
          if (m.pair != null)
            if ((numOf('m_${m.key}'), numOf('m_${m.pair}')) case (final double d, final double e) when (d - e).abs() >= 1.5)
              (name: m.name.replaceAll(' D', '').toLowerCase(), diff: d - e),
      ];

  String get goalName {
    if (draft.obj == 'outro') {
      return (draft.objOutro == null || draft.objOutro!.trim().isEmpty) ? 'Outro' : draft.objOutro!;
    }
    for (final g in PresencialCatalog.goals) {
      if (g.key == draft.obj) return g.name;
    }
    return '';
  }
}

/// O `[CascadingParameter] PresencialSession` + `PresencialPart` do APP: as partes do fluxo
/// leem a sessão por [of] e se redesenham a cada mudança dela.
class PresencialScope extends InheritedNotifier<PresencialSession> {
  const PresencialScope({super.key, required PresencialSession session, required super.child}) : super(notifier: session);

  static PresencialSession of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PresencialScope>()!.notifier!;
}

/// Campos por seção, leitura da anterior e montagem dos pedidos à API.
abstract final class PresencialFields {
  /// Ordem do teclado na seção (dobras em rodízio: todas na 1ª, depois na 2ª, depois a 3ª pedida).
  static List<String> order(PresencialSession s, String? section) {
    final d = s.draft;
    final keys = <String>[];
    switch (section) {
      case 'hoje':
        keys.addAll(['pas1', 'pad1']);
        if (d.pa2) keys.addAll(['pas2', 'pad2']);
        keys.addAll(['fc', 'spo2']);
      case 'comp':
        keys.add('peso');
        // Reavaliação com estatura no perfil: o campo aparece fixo, fora do teclado.
        if (!heightFromProfile(s)) keys.add('altura');
        final protocol = PresencialCatalog.protocolByKey(d.method);
        if (protocol?.kind == ProtocolKind.skinfold) {
          final sites = protocol!.sitesFor(s.sex);
          keys.addAll(sites.map((x) => 'sf_${x}_1'));
          keys.addAll(sites.map((x) => 'sf_${x}_2'));
          keys.addAll(sites.where((x) => needsThird(s, x) || s.numOf('sf_${x}_3') != null).map((x) => 'sf_${x}_3'));
        } else if (protocol?.kind == ProtocolKind.navy) {
          keys.addAll(navyMeasures(s.sex).map((m) => 'm_$m'));
        } else if (protocol?.kind == ProtocolKind.external) {
          keys.add('ext_gc');
        }
        if (protocol?.kind == ProtocolKind.bio || d.bia) {
          keys.addAll(['bia_gc', 'bia_mm', 'bia_agua', 'bia_visc', 'bia_tmb', 'bia_af']);
        }
      case 'med':
        keys.addAll(PresencialCatalog.measures.where((m) => d.lados || !m.isLeft).map((m) => 'm_${m.key}'));
      case 'post':
        keys.addAll(['sr', 'ktw_d', 'ktw_e', 'ombro_cm_d', 'ombro_cm_e', 'quad_cm_d', 'quad_cm_e']);
      case 'forca':
        keys.addAll(['grip_d', 'grip_e', 'push', 'situp', 'plank', 'rm_kg', 'rm_reps', 'jump', 'sts']);
      case 'cardio':
        keys.addAll(switch (d.cardio) {
          'cooper' => ['cooper'],
          'tc6' => ['tc6', 'tc6_fc'],
          'rock' => ['rock_t', 'rock_fc'],
          'banco' => ['banco_fc'],
          'c3k' => ['t3k_min', 't3k_s', 't3k_fc'],
          'erg' => ['erg_vo2', 'erg_fcmax', 'erg_lv1fc', 'erg_lv1v', 'erg_lv2fc', 'erg_lv2v'],
          _ => <String>[],
        });
    }
    return keys;
  }

  static bool heightFromProfile(PresencialSession s) => s.re && s.avaliado.altura != null && s.numOf('altura') == null;

  static List<String> navyMeasures(String? sex) =>
      sex == 'F' ? const ['pescoco', 'cintura', 'abdomen', 'quadril'] : const ['pescoco', 'cintura', 'abdomen'];

  /// A 3ª medida da dobra: as duas primeiras diferem mais de 5% da média delas.
  static bool needsThird(PresencialSession s, String site) {
    final a = s.numOf('sf_${site}_1'), b = s.numOf('sf_${site}_2');
    return a != null && b != null && a > 0 && b > 0 && (a - b).abs() / ((a + b) / 2) > 0.05;
  }

  /// Valor do ponto como a API calcula: mediana das 3; com 2, média; com 1, ela.
  static double? siteValue(PresencialSession s, String site) {
    final a = s.numOf('sf_${site}_1');
    if (a == null) return null;
    final b = s.numOf('sf_${site}_2');
    if (b == null) return a;
    final c = s.numOf('sf_${site}_3');
    if (c != null) return ([a, b, c]..sort())[1];
    return (a + b) / 2;
  }

  static bool hasData(PresencialSession s, String section) {
    final d = s.draft;
    bool any(Iterable<String> keys) => keys.any((k) => s.numOf(k) != null);
    return switch (section) {
      'saude' => d.obj != null || d.treino != null || d.status != null || d.parq.any((x) => x) || d.risk.isNotEmpty ||
          d.conds.isNotEmpty || d.meds.isNotEmpty || d.lesoes.isNotEmpty || d.sono != null || d.mudou.isNotEmpty,
      'hoje' => d.hoje.isNotEmpty || d.sente != null || any(const ['pas1', 'pad1', 'fc', 'spo2']),
      'comp' => any(order(s, 'comp')),
      'med' => any(PresencialCatalog.measures.map((m) => 'm_${m.key}')),
      'fotos' => false, // as fotos vão direto para a API; a página sabe se há alguma
      'post' => any(const ['sr', 'ktw_d', 'ktw_e', 'ombro_cm_d', 'ombro_cm_e', 'quad_cm_d', 'quad_cm_e']) ||
          d.mob.isNotEmpty || d.squat.isNotEmpty || d.post.isNotEmpty,
      'forca' => any(order(s, 'forca')),
      'cardio' => any(order(s, 'cardio')),
      _ => false,
    };
  }

  // ───────────── Anterior → chaves dos campos ─────────────

  static Map<String, double?> lastValues(Avaliacao? last) {
    final v = <String, double?>{};
    if (last == null) return v;
    final c = last.composition;
    if (c != null) {
      v['peso'] = c.weight;
      v['m_pescoco'] = c.neck;
      v['m_ombros'] = c.shoulder;
      v['m_peito'] = c.chest;
      v['m_cintura'] = c.waist;
      v['m_abdomen'] = c.abdomen;
      v['m_quadril'] = c.hip;
      v['m_braco_d'] = c.armRight;
      v['m_braco_e'] = c.armLeft;
      v['m_antebraco_d'] = c.forearmRight;
      v['m_antebraco_e'] = c.forearmLeft;
      v['m_coxa_d'] = c.thighRight;
      v['m_coxa_e'] = c.thighLeft;
      v['m_pant_d'] = c.calfRight;
      v['m_pant_e'] = c.calfLeft;
      v['sf_pe'] = c.skinfoldChest;
      v['sf_ax'] = c.skinfoldAxilla;
      v['sf_tr'] = c.skinfoldTriceps;
      v['sf_sb'] = c.skinfoldSubscapular;
      v['sf_ab'] = c.skinfoldAbdominal;
      v['sf_si'] = c.skinfoldSuprailiac;
      v['sf_cx'] = c.skinfoldThigh;
      v['sf_bi'] = c.skinfoldBiceps;
      v['sf_pa'] = c.skinfoldCalf;
      for (final site in PresencialCatalog.skinfolds) {
        v['sf_${site.key}_1'] = v['sf_${site.key}'];
      }
    }
    final p = last.physical;
    if (p != null) {
      v['fc'] = p.restingHeartRate?.toDouble();
      v['spo2'] = p.oxygenSaturation?.toDouble();
      v['grip_d'] = p.gripRight;
      v['grip_e'] = p.gripLeft;
      v['sr'] = p.sitReachRight;
    }
    final pr = last.presencial;
    if (pr != null) {
      double? t(String tipo, String key) => pr.teste(tipo)?.valor(key);
      v['pas1'] = t('pa', 's1');
      v['pad1'] = t('pa', 'd1');
      v['push'] = t('flexao', 'reps');
      v['situp'] = t('abdominal', 'reps');
      v['plank'] = t('prancha', 'segundos');
      v['jump'] = t('salto', 'cm');
      v['sts'] = t('sentarLevantar', 'reps');
      v['sr'] = t('sentarAlcancar', 'cm') ?? v['sr'];
      v['ktw_d'] = t('tornozelo', 'd');
      v['ktw_e'] = t('tornozelo', 'e');
      v['ombro_cm_d'] = t('ombro', 'd');
      v['ombro_cm_e'] = t('ombro', 'e');
      v['quad_cm_d'] = t('quadril', 'd');
      v['quad_cm_e'] = t('quadril', 'e');
      v['rm_kg'] = t('rm', 'carga');
      v['rm_reps'] = t('rm', 'reps');
      v['cooper'] = t('cooper', 'metros');
      v['tc6'] = t('caminhada6', 'metros');
    }
    return v;
  }

  // ───────────── Avaliação salva → rascunho (ver e editar) ─────────────

  /// O inverso de [toUpdate]: remonta o rascunho de uma presencial já finalizada (a API
  /// apaga o `DraftData` ao finalizar) para abrir no mesmo fluxo da criação.
  static PresencialDraft fromAvaliacao(Avaliacao a) {
    final pr = a.presencial;
    final d = PresencialDraft()
      ..sel = [...?pr?.secoes]
      ..preset = pr?.predefinicao
      ..metas = [...?pr?.metas]
      ..recado = pr?.recado
      ..method = PresencialCatalog.protocolByApi(a.composition?.bodyFatMethod)?.key
      ..dens = a.composition?.densityFormula ?? 'Siri';
    d.step = d.sel.isEmpty ? null : d.sel.first;
    final next = pr?.proximaAvaliacaoEm;
    if (next != null) {
      final at = a.assessedAt;
      final days = DateTime.utc(next.year, next.month, next.day).difference(DateTime.utc(at.year, at.month, at.day)).inDays;
      d.proxSemanas = roundHalfEven(days / 7);
    }

    void n(String key, double? value) {
      if (value != null) d.num[key] = value;
    }

    final c = a.composition;
    if (c != null) {
      n('peso', c.weight);
      n('altura', c.height);
      n('m_pescoco', c.neck);
      n('m_ombros', c.shoulder);
      n('m_peito', c.chest);
      n('m_cintura', c.waist);
      n('m_abdomen', c.abdomen);
      n('m_quadril', c.hip);
      n('m_braco_d', c.armRight);
      n('m_braco_e', c.armLeft);
      n('m_antebraco_d', c.forearmRight);
      n('m_antebraco_e', c.forearmLeft);
      n('m_coxa_d', c.thighRight);
      n('m_coxa_e', c.thighLeft);
      n('m_pant_d', c.calfRight);
      n('m_pant_e', c.calfLeft);
      n('bia_gc', c.scaleBodyFat);
      n('bia_mm', c.scaleMuscleMass);
      n('bia_agua', c.scaleWater);
      n('bia_visc', c.scaleVisceralFat?.toDouble());
      if (d.method == 'ext') n('ext_gc', c.bodyFatPercent);
    }
    // Sem lado esquerdo medido, a seção abre só com o direito (como foi preenchida).
    final ms = PresencialCatalog.measures;
    d.lados = ms.where((m) => m.isLeft).any((m) => d.num.containsKey('m_${m.key}')) ||
        !ms.any((m) => d.num.containsKey('m_${m.key}'));

    final p = a.physical;
    if (p != null) {
      n('fc', p.restingHeartRate?.toDouble());
      n('spo2', p.oxygenSaturation?.toDouble());
      n('grip_d', p.gripRight);
      n('grip_e', p.gripLeft);
      n('sr', p.sitReachRight);
    }

    for (final dobra in pr?.dobras ?? const <DobraView>[]) {
      final site = PresencialCatalog.skinfolds.where((x) => x.api == dobra.site).firstOrNull;
      if (site == null) continue;
      n('sf_${site.key}_1', dobra.first);
      n('sf_${site.key}_2', dobra.second);
      n('sf_${site.key}_3', dobra.third);
    }

    double? t(String tipo, String key) => pr?.teste(tipo)?.valor(key);
    n('pas1', t('pa', 's1'));
    n('pad1', t('pa', 'd1'));
    n('pas2', t('pa', 's2'));
    n('pad2', t('pa', 'd2'));
    d.pa2 = d.num.containsKey('pas2');
    n('sr', t('sentarAlcancar', 'cm'));
    n('ktw_d', t('tornozelo', 'd'));
    n('ktw_e', t('tornozelo', 'e'));
    n('ombro_cm_d', t('ombro', 'd'));
    n('ombro_cm_e', t('ombro', 'e'));
    n('quad_cm_d', t('quadril', 'd'));
    n('quad_cm_e', t('quadril', 'e'));
    n('push', t('flexao', 'reps'));
    if (t('flexao', 'joelhos') == 1) d.pushMod = 'joelhos';
    n('situp', t('abdominal', 'reps'));
    n('plank', t('prancha', 'segundos'));
    n('jump', t('salto', 'cm'));
    n('sts', t('sentarLevantar', 'reps'));
    n('rm_kg', t('rm', 'carga'));
    n('rm_reps', t('rm', 'reps'));
    n('cooper', t('cooper', 'metros'));
    n('tc6', t('caminhada6', 'metros'));
    n('tc6_fc', t('caminhada6', 'fc'));
    n('rock_t', t('rockport', 'minutos'));
    n('rock_fc', t('rockport', 'fc'));
    n('banco_fc', t('banco', 'fc'));
    final secs = t('corrida3000', 'segundos');
    if (secs != null) {
      n('t3k_min', (secs / 60).floorToDouble());
      n('t3k_s', secs % 60);
    }
    n('t3k_fc', t('corrida3000', 'fc'));
    n('erg_vo2', t('ergo', 'vo2'));
    n('erg_fcmax', t('ergo', 'fcMax'));
    n('erg_lv1fc', t('ergo', 'lv1Fc'));
    n('erg_lv1v', t('ergo', 'lv1Vel'));
    n('erg_lv2fc', t('ergo', 'lv2Fc'));
    n('erg_lv2v', t('ergo', 'lv2Vel'));

    // Patologias e remédios fora da lista fixa são o "Outra"/"Outro" com o texto livre.
    for (final name in a.patologias) {
      if (PresencialCatalog.conditions.contains(name) && name != 'Outra') {
        d.conds.add(name);
      } else {
        if (!d.conds.contains('Outra')) d.conds.add('Outra');
        // ponytail: o fluxo só tem um campo "Outra"; duas patologias livres viram uma só, separadas por vírgula.
        d.condOutra = d.condOutra == null ? name : '${d.condOutra}, $name';
      }
    }
    for (final med in a.medicamentos) {
      d.meds.add(med.nome);
      if (med.dosagem != null && med.dosagem!.trim().isNotEmpty) d.medNome[med.nome] = med.dosagem!;
    }
    for (final dor in a.dores) {
      d.lesoes[dor.region] = dor.antiga ? 'antiga' : 'dor';
      if (!dor.antiga) d.eva[dor.region] = dor.intensity;
      if (dor.note != null && dor.note!.trim().isNotEmpty) d.dorObs[dor.region] = dor.note!;
    }

    if (pr?.dadosClinicos case final Map<String, dynamic> doc) _readClinical(doc, d);
    d.cardio ??= PresencialCatalog.cardio.where((x) => pr?.teste(x.api) != null).firstOrNull?.key;
    d.rmEx ??= pr?.teste('rm')?.texto;
    return d;
  }

  /// Lê o documento clínico gravado por [_clinical] de volta para o rascunho.
  static void _readClinical(Map<String, dynamic> doc, PresencialDraft d) {
    String? str(String name) => doc[name] is String ? doc[name] as String : null;
    int? integer(String name) => doc[name] is int ? doc[name] as int : null;

    if (doc['parq'] case final List parq) {
      for (var i = 0; i < parq.length && i < d.parq.length; i++) {
        d.parq[i] = parq[i] == true;
      }
    }
    d.status = str('status');
    d.freq = integer('freq');
    d.fuma = str('fuma');
    d.fumaHa = str('fumaHa');
    d.fumaQt = str('fumaQt');
    d.obj = str('objetivo');
    d.objOutro = str('objetivoOutro');
    d.treino = str('treino');
    d.parado = str('parado');
    d.modal = _strList(doc['modalidades']);
    d.modalOutra = str('modalidadeOutra');
    d.mudou = _strList(doc['mudou']);
    d.atestado = str('atestado');
    d.risk = _strList(doc['riscos']);
    d.riskFam = _strList(doc['riscoFamilia']);
    d.riskOutro = str('riscoOutro');
    d.sono = str('sono');
    d.estresse = integer('estresse');
    d.trab = str('trabalho');
    d.alcool = str('alcool');
    if (doc['alimentacao'] case final Map<String, dynamic> alim) {
      d.alimOpen = true;
      d.alimRef = alim['refeicoes'] is num ? (alim['refeicoes'] as num).toInt() : null;
      d.alimAgua = alim['agua'] is String ? alim['agua'] as String : null;
      d.alimRestr = _strList(alim['restricoes']);
      d.alimSup = _strList(alim['suplementos']);
      d.alimIntest = alim['intestino'] is String ? alim['intestino'] as String : null;
    }
    d.hoje = _strList(doc['preparo']);
    d.sente = str('sente');
    if (doc['bioimpedancia'] case final Map<String, dynamic> bio) {
      d.bia = d.method != 'bio';
      if (bio['tmb'] is num) d.num['bia_tmb'] = (bio['tmb'] as num).toDouble();
      if (bio['anguloFase'] is num) d.num['bia_af'] = (bio['anguloFase'] as num).toDouble();
    }
    final laudo = str('laudo');
    if (laudo != null) d.ext = laudo;
    if (doc['mobilidade'] case final Map<String, dynamic> mob) {
      for (final e in mob.entries) {
        if (e.value is String) d.mob[e.key] = e.value as String;
      }
    }
    d.squat = _strList(doc['agachamento']);
    d.post = _strList(doc['postura']);
    d.rmEx = str('rmExercicio');
    d.cardio = str('cardio');
  }

  // ───────────── Pedidos à API ─────────────

  static PresencialPreviewRequest toPreview(PresencialSession s, String ownerId) =>
      PresencialPreviewRequest(ownerId, _composition(s), _physical(s), _patologias(s), _medicamentos(s), _presencial(s));

  static UpdateAvaliacaoRequest toUpdate(PresencialSession s, int version) => UpdateAvaliacaoRequest(
        expectedVersion: version,
        objetivo: s.goalName.isNotEmpty ? _trim(s.goalName, 100) : null,
        contraindicacaoMedica: s.draft.parq.any((x) => x),
        patologias: _patologias(s),
        medicamentos: _medicamentos(s),
        dores: _dores(s),
        composition: _composition(s),
        physical: _physical(s),
        finalize: true,
        presencial: _presencial(s),
      );

  static String _trim(String text, int max) => text.length <= max ? text : text.substring(0, max);

  static bool _blank(String? v) => v == null || v.trim().isEmpty;

  static List<String> _patologias(PresencialSession s) => {
        for (final c in s.draft.conds)
          c == 'Outra' && !_blank(s.draft.condOutra) ? _trim(s.draft.condOutra!.trim(), 100) : c,
      }.toList();

  static List<MedicamentoInput> _medicamentos(PresencialSession s) => [
        for (final m in s.draft.meds)
          MedicamentoInput(m, _blank(s.draft.medNome[m]) ? null : _trim(s.draft.medNome[m]!.trim(), 100), null),
      ];

  static List<DorInput> _dores(PresencialSession s) => [
        for (final l in s.draft.lesoes.entries)
          DorInput(
            l.key,
            PresencialCatalog.painName(l.key),
            l.value == 'dor' ? (s.draft.eva[l.key] ?? 0) : 0,
            _blank(s.draft.dorObs[l.key]) ? null : _trim(s.draft.dorObs[l.key]!.trim(), 300),
            l.value == 'antiga',
          ),
      ];

  static CompositionInput? _composition(PresencialSession s) {
    if (!s.hasData('comp') && !s.hasData('med')) return null;
    double? m(String key) => s.numOf('m_$key');
    return CompositionInput(
      weight: s.numOf('peso'), height: s.height, neck: m('pescoco'), shoulder: m('ombros'), chest: m('peito'),
      waist: m('cintura'), abdomen: m('abdomen'), hip: m('quadril'),
      armRight: m('braco_d'), armLeft: m('braco_e'), thighRight: m('coxa_d'), thighLeft: m('coxa_e'),
      calfRight: m('pant_d'), calfLeft: m('pant_e'),
      scaleBodyFat: s.numOf('bia_gc'), scaleMuscleMass: s.numOf('bia_mm'), scaleWater: s.numOf('bia_agua'),
      scaleVisceralFat: s.numOf('bia_visc')?.truncate(),
      forearmRight: m('antebraco_d'), forearmLeft: m('antebraco_e'),
    );
  }

  static PhysicalInput _physical(PresencialSession s) {
    String? pressure;
    final s1 = s.numOf('pas1'), d1 = s.numOf('pad1');
    if (s1 != null && d1 != null) {
      final sys = (s1 + (s.numOf('pas2') ?? s1)) / 2;
      final dia = (d1 + (s.numOf('pad2') ?? d1)) / 2;
      // `Math.Round(decimal)` do .NET: meio vai para o par.
      pressure = '${roundHalfEven(sys)}/${roundHalfEven(dia)}';
    }
    return PhysicalInput(
      bloodPressure: pressure,
      restingHeartRate: s.numOf('fc')?.truncate(),
      oxygenSaturation: s.numOf('spo2')?.truncate(),
      gripRight: s.numOf('grip_d'),
      gripLeft: s.numOf('grip_e'),
      sitReachRight: s.numOf('sr'),
      maxHeartRate: s.numOf('erg_fcmax')?.truncate(),
    );
  }

  static PresencialInput _presencial(PresencialSession s) {
    final d = s.draft;
    final protocol = PresencialCatalog.protocolByKey(d.method);
    final selected = s.selected;
    final dobras = <DobraInput>[];
    if (protocol?.kind == ProtocolKind.skinfold) {
      for (final site in protocol!.sitesFor(s.sex)) {
        final first = s.numOf('sf_${site}_1');
        if (first == null) continue;
        final second = s.numOf('sf_${site}_2');
        dobras.add(DobraInput(PresencialCatalog.skinfold(site).api, first, second,
            second == null ? null : s.numOf('sf_${site}_3')));
      }
    }

    final testes = <TesteInput>[];
    void test(String tipo, List<(String, String)> fields) {
      final values = {
        for (final (key, field) in fields)
          if (s.numOf(field) != null) key: s.numOf(field),
      };
      if (values.isNotEmpty) testes.add(TesteInput(tipo, values));
    }

    test('pa', [('s1', 'pas1'), ('d1', 'pad1'), ('s2', 'pas2'), ('d2', 'pad2')]);
    test('sentarAlcancar', [('cm', 'sr')]);
    test('tornozelo', [('d', 'ktw_d'), ('e', 'ktw_e')]);
    test('ombro', [('d', 'ombro_cm_d'), ('e', 'ombro_cm_e')]);
    test('quadril', [('d', 'quad_cm_d'), ('e', 'quad_cm_e')]);
    final reps = s.numOf('push');
    if (reps != null) testes.add(TesteInput('flexao', {'reps': reps, 'joelhos': d.pushMod == 'joelhos' ? 1 : 0}));
    test('abdominal', [('reps', 'situp')]);
    test('prancha', [('segundos', 'plank')]);
    test('salto', [('cm', 'jump')]);
    test('sentarLevantar', [('reps', 'sts')]);
    if (s.numOf('rm_kg') != null || s.numOf('rm_reps') != null) {
      testes.add(TesteInput('rm', {'carga': s.numOf('rm_kg'), 'reps': s.numOf('rm_reps')}, d.rmEx));
    }
    switch (d.cardio) {
      case 'cooper':
        test('cooper', [('metros', 'cooper')]);
      case 'tc6':
        test('caminhada6', [('metros', 'tc6'), ('fc', 'tc6_fc')]);
      case 'rock':
        test('rockport', [('minutos', 'rock_t'), ('fc', 'rock_fc')]);
      case 'banco':
        test('banco', [('fc', 'banco_fc')]);
      case 'c3k':
        final min = s.numOf('t3k_min');
        if (min != null) {
          testes.add(TesteInput('corrida3000', {'segundos': min * 60 + (s.numOf('t3k_s') ?? 0), 'fc': s.numOf('t3k_fc')}));
        }
      case 'erg':
        test('ergo', [
          ('vo2', 'erg_vo2'), ('fcMax', 'erg_fcmax'), ('lv1Fc', 'erg_lv1fc'),
          ('lv1Vel', 'erg_lv1v'), ('lv2Fc', 'erg_lv2fc'), ('lv2Vel', 'erg_lv2v'),
        ]);
    }

    final informed = switch (protocol?.kind) {
      ProtocolKind.bio => s.numOf('bia_gc'),
      ProtocolKind.external => s.numOf('ext_gc'),
      _ => null,
    };
    final weeks = d.proxSemanas;

    return PresencialInput(
      secoes: selected,
      secoesPuladas: [for (final k in selected) if (k != 'fotos' && !s.hasData(k)) k],
      predefinicao: d.preset,
      metas: d.metas,
      recado: _blank(d.recado) ? null : d.recado!.trim(),
      proximaAvaliacaoEm: weeks == null ? null : DateTime(s.date.year, s.date.month, s.date.day + weeks * 7),
      metodo: protocol?.api,
      densidade: protocol?.usesDensity == true ? d.dens : null,
      bodyFatInformado: informed != null && informed >= 2 && informed <= 75 ? informed : null,
      dobras: dobras,
      testes: testes,
      dadosClinicos: _clinical(s),
    );
  }

  /// Documento clínico: a API lê parq/status/freq/reavaliacao/fuma; o resto é do app (apresentação, PDF).
  static Map<String, dynamic> _clinical(PresencialSession s) {
    final d = s.draft;
    return {
      'v': 1,
      'parq': [...d.parq],
      'reavaliacao': s.re,
      'status': d.status,
      'freq': d.freq,
      'fuma': d.fuma,
      'fumaHa': d.fumaHa,
      'fumaQt': d.fumaQt,
      'objetivo': d.obj,
      'objetivoOutro': d.objOutro,
      'treino': d.treino,
      'parado': d.parado,
      'modalidades': [...d.modal],
      'modalidadeOutra': d.modalOutra,
      'mudou': [...d.mudou],
      'atestado': d.atestado,
      'riscos': [...d.risk],
      'riscoFamilia': [...d.riskFam],
      'riscoOutro': d.riskOutro,
      'sono': d.sono,
      'estresse': d.estresse,
      'trabalho': d.trab,
      'alcool': d.alcool,
      'alimentacao': d.alimOpen
          ? {
              'refeicoes': d.alimRef,
              'agua': d.alimAgua,
              'restricoes': [...d.alimRestr],
              'suplementos': [...d.alimSup],
              'intestino': d.alimIntest,
            }
          : null,
      'preparo': [...d.hoje],
      'sente': d.sente,
      'bioimpedancia': d.bia || d.method == 'bio' ? {'tmb': s.numOf('bia_tmb'), 'anguloFase': s.numOf('bia_af')} : null,
      'laudo': d.method == 'ext' ? d.ext : null,
      'mobilidade': {...d.mob},
      'agachamento': [...d.squat],
      'postura': [...d.post],
      'rmExercicio': d.rmEx,
      'cardio': d.cardio,
    };
  }
}
