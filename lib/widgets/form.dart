import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// `.form-control` com o `<label>` acima (`.form-label`: apagado, peso 600).
/// Linha de 1 px na borda, areia no foco, raio 8. `numeric` aplica a regra 3 (mono) e o
/// teclado numérico (Jakob); `decimal` aceita vírgula e ponto (Postel).
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.label,
    this.controller,
    this.hint,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.enabled = true,
    this.readOnly = false,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.autofillHints,
    this.numeric = false,
    this.decimal = false,
    this.suffix,
    this.focusNode,
    this.onTap,
    this.error,
    this.monoText = false,
  });

  final String? label;
  final TextEditingController? controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final bool enabled;
  final bool readOnly;
  final int? maxLength;
  final int? maxLines;
  final int? minLines;
  final Iterable<String>? autofillHints;
  final bool numeric;
  final bool decimal;
  final Widget? suffix;
  final FocusNode? focusNode;
  final VoidCallback? onTap;

  /// Mensagem de validação embaixo do campo (`ValidationMessage`).
  final String? error;

  /// Texto que é dado (código, telefone) sem filtrar só dígitos: só a fonte mono.
  final bool monoText;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isData = numeric || decimal || monoText;
    final base = isData ? mono(context, size: 16) : TextStyle(fontSize: 16, color: c.text);

    OutlineInputBorder line(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: color),
        );

    final field = TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onTap: onTap,
      enabled: enabled,
      readOnly: readOnly,
      obscureText: obscureText,
      maxLength: maxLength,
      maxLines: obscureText ? 1 : maxLines,
      minLines: minLines,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      keyboardType: keyboardType ??
          (decimal
              ? const TextInputType.numberWithOptions(decimal: true)
              : numeric
                  ? TextInputType.number
                  : null),
      inputFormatters: decimal
          ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
          : numeric
              ? [FilteringTextInputFormatter.digitsOnly]
              : null,
      style: base.copyWith(color: enabled ? c.text : c.textMuted),
      cursorColor: c.text,
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: base.copyWith(color: c.textMuted),
        filled: true,
        // Desabilitado e somente leitura ganham o fundo elevado; só o desabilitado apaga o texto.
        // Somente leitura que abre um seletor ao tocar (data) continua com cara de campo.
        fillColor: enabled && (!readOnly || onTap != null) ? c.fieldBg : c.surface2,
        counterText: '',
        suffixIcon: suffix,
        constraints: const BoxConstraints(minHeight: kMinTouch),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        border: line(c.border),
        enabledBorder: line(c.border),
        disabledBorder: line(c.border),
        focusedBorder: line(c.sand),
      ),
    );

    if (label == null && error == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null) ...[FieldLabel(label!), const SizedBox(height: 6)],
        field,
        if (error != null) FieldError(error!),
      ],
    );
  }
}

/// `label` / `.form-label`.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(color: context.colors.textMuted, fontWeight: FontWeight.w600, fontSize: 14.4));
}

/// `.validation-message`: texto da regra que falhou, logo abaixo do campo.
class FieldError extends StatelessWidget {
  const FieldError(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Semantics(
          liveRegion: true,
          child: Text(text, style: TextStyle(color: context.colors.text, fontSize: 13.6)),
        ),
      );
}

/// `<select class="form-control">`: mesmo desenho do campo, lista nativa ao tocar.
class AppSelect<T> extends StatelessWidget {
  const AppSelect({
    super.key,
    this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.error,
  });

  final String? label;
  final T value;
  final List<(T, String)> options;

  /// `null` desabilita.
  final ValueChanged<T>? onChanged;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onChanged != null;
    OutlineInputBorder line(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: color),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null) ...[FieldLabel(label!), const SizedBox(height: 6)],
        DropdownButtonFormField<T>(
          initialValue: value,
          isExpanded: true,
          onChanged: enabled ? (v) => v == null ? null : onChanged!(v) : null,
          dropdownColor: c.surface2,
          borderRadius: BorderRadius.circular(AppRadius.md),
          style: TextStyle(fontSize: 16, color: enabled ? c.text : c.textMuted, fontFamily: AppFonts.sans),
          iconEnabledColor: c.text,
          iconDisabledColor: c.textMuted,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: enabled ? c.fieldBg : c.surface2,
            constraints: const BoxConstraints(minHeight: kMinTouch),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            border: line(c.border),
            enabledBorder: line(c.border),
            disabledBorder: line(c.border),
            focusedBorder: line(c.sand),
          ),
          items: [for (final (v, text) in options) DropdownMenuItem(value: v, child: Text(text))],
        ),
        if (error != null) FieldError(error!),
      ],
    );
  }
}

/// Postel: lê "72,5", "72.5" ou " 72 " como número. `null` quando não é número.
double? parseDecimal(String raw) {
  final s = raw.trim().replaceAll(',', '.');
  if (s.isEmpty) return null;
  return double.tryParse(s);
}
