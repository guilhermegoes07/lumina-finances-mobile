import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/utils/money.dart';

void main() {
  group('parseMoney (pt-BR)', () {
    final casos = <String, double?>{
      '1.234,56': 1234.56,
      'R\$ 1.234,56': 1234.56,
      '1234,56': 1234.56,
      '1234.56': 1234.56,
      '1.234': 1234,
      '1.5': 1.5,
      '0,99': 0.99,
      '150': 150,
      ' 10 ': 10,
      '12.345.678,9': 12345678.9,
      '1e3': null,
      'abc': null,
      '': null,
      '-5': null,
      '1,2,3': null,
      '1.23,4': null,
      '1,234': null,
    };
    casos.forEach((entrada, esperado) {
      test('"$entrada" -> $esperado', () {
        expect(parseMoney(entrada), esperado);
      });
    });
  });

  group('validateMoney', () {
    test('vazio e zero são recusados', () {
      expect(validateMoney(''), isNotNull);
      expect(validateMoney('0,00'), isNotNull);
    });
    test('valor válido passa', () {
      expect(validateMoney('1.234,56'), isNull);
    });
    test('zero permitido quando allowZero', () {
      expect(validateMoney('0', allowZero: true), isNull);
    });
  });

  group('parseBrDate', () {
    final hoje = DateTime(2026, 12, 2);
    test('formatos aceitos', () {
      expect(parseBrDate('05/11', today: hoje), DateTime(2026, 11, 5));
      expect(parseBrDate('5/1/27', today: hoje), DateTime(2027, 1, 5));
      expect(parseBrDate('31-12-2019', today: hoje), DateTime(2019, 12, 31));
    });
    test('datas impossíveis', () {
      expect(parseBrDate('31/02/2026'), isNull);
      expect(parseBrDate('13/13'), isNull);
      expect(parseBrDate('ontem'), isNull);
    });
  });
}
