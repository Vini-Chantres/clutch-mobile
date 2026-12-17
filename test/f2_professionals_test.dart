import 'package:clutch/api/professionals_api.dart';
import 'package:clutch/pages/professionals/professional_catalog_page.dart';
import 'package:clutch/pages/professionals/professional_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catÃ¡logo: query igual ao ProfessionalsApi.SearchAsync', () {
    expect(catalogQuery(page: 0), 'api/professionals?role=personal&page=1');
    expect(
      catalogQuery(name: ' Ana Lu ', city: '', state: 'SP', page: 2, role: 'nutritionist', minimumRating: 4),
      'api/professionals?role=nutritionist&page=2&name=Ana%20Lu&state=SP&minimumRating=4',
    );
  });

  test('ranking: posiÃ§Ã£o soma as pÃ¡ginas e nota em pt-BR', () {
    expect(rankPosition(1, 12, 0), 1);
    expect(rankPosition(3, 12, 4), 29);
    expect(formatRating(4.25), '4,3');
    expect(formatRating(5), '5,0');
  });

  test('filtros: limpar mantÃ©m a profissÃ£o; posiÃ§Ã£o sÃ³ sem filtro', () {
    const f = CatalogFilters(role: 'nutritionist', name: 'x', minimumRating: 3);
    expect(f.unfiltered, isFalse);
    expect(f.cleared().role, 'nutritionist');
    expect(f.cleared().unfiltered, isTrue);
  });

  test('item do catÃ¡logo: links sÃ³ com contato publicado', () {
    final p = ProfessionalCatalogItem.fromJson({
      'userId': 'u', 'role': 'personal', 'name': 'N', 'city': 'Recife', 'state': 'PE',
      'publicEmail': 'a@b.c', 'publicWhatsappForLink': '5581999', 'averageRating': 4.5, 'reviewCount': 2,
    });
    expect(p.emailUrl, 'mailto:a@b.c');
    expect(p.whatsappUrl, 'https://wa.me/5581999');
    expect(p.location, 'Recife/PE');
    expect(ProfessionalCatalogItem.fromJson({'userId': 'u', 'role': 'personal', 'name': 'N'}).location, isNull);
  });
}
