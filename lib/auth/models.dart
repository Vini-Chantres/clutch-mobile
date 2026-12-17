// Espelha o contrato da API (Application.Auth.AuthDtos), como o `AuthModels.cs` do APP.
// Se o contrato mudar, estes tipos acompanham. JSON em camelCase, como o System.Text.Json.

import 'package:flutter/foundation.dart';

/// `DateOnly` da API: "yyyy-MM-dd".
String formatDateOnly(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? parseDateOnly(Object? v) => v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;

@immutable
class UserAddress {
  const UserAddress({
    required this.postalCode,
    required this.street,
    required this.number,
    this.complement,
    required this.neighborhood,
    required this.city,
    required this.state,
  });

  final String postalCode, street, number, neighborhood, city, state;
  final String? complement;

  factory UserAddress.fromJson(Map<String, dynamic> j) => UserAddress(
        postalCode: j['postalCode'] as String? ?? '',
        street: j['street'] as String? ?? '',
        number: j['number'] as String? ?? '',
        complement: j['complement'] as String?,
        neighborhood: j['neighborhood'] as String? ?? '',
        city: j['city'] as String? ?? '',
        state: j['state'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'postalCode': postalCode,
        'street': street,
        'number': number,
        'complement': complement,
        'neighborhood': neighborhood,
        'city': city,
        'state': state,
      };
}

@immutable
class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.username,
    required this.role,
    this.biologicalSex,
    this.dateOfBirth,
    this.whatsapp,
    this.photoUrl,
    this.avatarUrl,
    this.photoFullUrl,
    this.address,
    this.socialLinks,
    this.height,
    this.needsTermsAcceptance = false,
  });

  final String id, email, username, role;
  final String? biologicalSex;
  final DateTime? dateOfBirth;

  /// Só dígitos: a API normaliza o que a máscara mandou.
  final String? whatsapp;

  /// URLs assinadas e temporárias (512, 256 e 1280 px). Expiram: não persistir.
  final String? photoUrl, avatarUrl, photoFullUrl;
  final UserAddress? address;
  final String? socialLinks;

  /// Altura em cm.
  final num? height;

  /// Conta antiga ou texto novo dos Termos: o app pede o aceite antes de liberar as telas.
  final bool needsTermsAcceptance;

  factory AuthUser.fromJson(Map<String, dynamic> j) => AuthUser(
        id: j['id'] as String,
        email: j['email'] as String? ?? '',
        username: j['username'] as String? ?? '',
        role: j['role'] as String? ?? '',
        biologicalSex: j['biologicalSex'] as String?,
        dateOfBirth: parseDateOnly(j['dateOfBirth']),
        whatsapp: j['whatsapp'] as String?,
        photoUrl: j['photoUrl'] as String?,
        avatarUrl: j['avatarUrl'] as String?,
        photoFullUrl: j['photoFullUrl'] as String?,
        address: j['address'] is Map<String, dynamic> ? UserAddress.fromJson(j['address']) : null,
        socialLinks: j['socialLinks'] as String?,
        height: j['height'] as num?,
        needsTermsAcceptance: j['needsTermsAcceptance'] as bool? ?? false,
      );

  /// Para o armazenamento da sessão: sem as URLs assinadas, que expiram.
  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'username': username,
        'role': role,
        'biologicalSex': biologicalSex,
        'dateOfBirth': dateOfBirth == null ? null : formatDateOnly(dateOfBirth!),
        'whatsapp': whatsapp,
        'address': address?.toJson(),
        'socialLinks': socialLinks,
        'height': height,
        'needsTermsAcceptance': needsTermsAcceptance,
      };
}

@immutable
class AuthResponse {
  const AuthResponse({required this.accessToken, this.refreshToken, required this.user});

  final String accessToken;
  final String? refreshToken;
  final AuthUser user;

  factory AuthResponse.fromJson(Map<String, dynamic> j) => AuthResponse(
        accessToken: j['accessToken'] as String,
        refreshToken: j['refreshToken'] as String?,
        user: AuthUser.fromJson(j['user'] as Map<String, dynamic>),
      );
}

/// Resposta do login: a sessão ou, para o admin, o desafio do segundo fator ([challenge]).
/// No primeiro login do admin vêm também a chave e o link do autenticador.
@immutable
class LoginResponse {
  const LoginResponse({this.session, this.challenge, this.secret, this.otpAuthUri});

  final AuthResponse? session;
  final String? challenge, secret, otpAuthUri;

  factory LoginResponse.fromJson(Map<String, dynamic> j) => LoginResponse(
        session: j['accessToken'] is String && j['user'] is Map<String, dynamic> ? AuthResponse.fromJson(j) : null,
        challenge: j['challenge'] as String?,
        secret: j['secret'] as String?,
        otpAuthUri: j['otpAuthUri'] as String?,
      );
}

@immutable
class InvitationDetails {
  const InvitationDetails({this.email, required this.inviterName});

  final String? email;
  final String inviterName;

  factory InvitationDetails.fromJson(Map<String, dynamic> j) =>
      InvitationDetails(email: j['email'] as String?, inviterName: j['inviterName'] as String? ?? '');
}
