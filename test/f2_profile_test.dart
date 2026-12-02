import 'package:clutch/app/format.dart';
import 'package:clutch/pages/profile/profile_page.dart';
import 'package:clutch/pages/profile/profile_widgets.dart';
import 'package:clutch/pages/profile/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('WhatsApp e CEP saem na máscara do APP', () {
    expect(formatWhatsapp(null), '—');
    expect(formatWhatsapp('5511988887777'), '(11) 98888-7777');
    expect(formatWhatsapp('1133334444'), '(11) 3333-4444');
    expect(formatWhatsapp('123'), '123');
    expect(formatPostalCode('13010111'), '13010-111');
    expect(formatPostalCode('130'), '130');
  });

  test('iniciais e rótulos do perfil', () {
    expect(initialsOf(''), '?');
    expect(initialsOf('ana'), 'A');
    expect(initialsOf('Ana Maria Souza'), 'AS');
    expect(sexLabel('female'), 'Feminino');
    expect(sexLabel(null), 'Não informado');
    expect(photoContentType('a.PNG'), 'image/png');
    expect(photoContentType('a.heic'), 'image/jpeg');
  });

  test('endereço valida como o AddressForm', () {
    Map<String, String> v({String cep = '13010-111', String street = 'Rua', String number = '1', String state = 'SP'}) =>
        validateAddress(
            postalCode: cep, street: street, number: number, complement: '', neighborhood: 'B', city: 'C', state: state);
    expect(v(), isEmpty);
    expect(v(cep: '')['postalCode'], 'Informe o CEP.');
    expect(v(cep: '1301')['postalCode'], 'CEP inválido.');
    expect(v(street: 'x' * 151)['street'], 'Máximo de 150 caracteres.');
    expect(v(number: ' ')['number'], 'Informe o número.');
    expect(v(state: '')['state'], 'Informe a UF.');
  });

  test('senha, arredondamento do .NET e nome do arquivo', () {
    expect(validatePasswordChange('1234567', '1234567'), 'A nova senha deve ter ao menos 8 caracteres.');
    expect(validatePasswordChange('12345678', '12345679'), 'A confirmação de senha não confere.');
    expect(validatePasswordChange('12345678', '12345678'), isNull);
    expect(roundHalfEven(42 / 7), 6);
    expect(roundHalfEven(2.5), 2);
    expect(roundHalfEven(3.5), 4);
    expect(roundHalfEven(3.4), 3);
    expect(exportFileName(DateTime(2026, 3, 4)), 'clutch-meus-dados-2026-03-04.json');
  });
}
