import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/import/ofx_parser.dart';
import 'package:lumina_finances/import/statement_model.dart';

String _fixture(String name) => File('test/import/fixtures/$name').readAsStringSync();

void main() {
  group('OFX 1.x (SGML)', () {
    late ParsedStatement st;
    setUpAll(() => st = OfxParser.parse(_fixture('ofx1_conta.ofx')));

    test('conta corrente com período, saldos e conta', () {
      expect(st.source, StatementSource.ofx);
      expect(st.kind, StatementKind.checking);
      expect(st.periodStart, DateTime(2026, 11, 1));
      expect(st.periodEnd, DateTime(2026, 11, 30));
      expect(st.closingBalance, closeTo(4719.54, 1e-9));
      // 4719,54 − (5000 − 1234,56 − 45,90) = 1000,00
      expect(st.openingBalance, closeTo(1000.00, 1e-9));
      expect(st.accountHint, '3456');
    });

    test('movimentos: data com fuso, vírgula decimal, FITID, MEMO/NAME, entidade', () {
      expect(st.entries, hasLength(3));
      final a = st.entries[0];
      expect(a.date, DateTime(2026, 11, 5));
      expect(a.amount, 5000.0);
      expect(a.externalId, 'TESTE-0001');
      expect(a.description, 'SALARIO EMPRESA FICTICIA LTDA');
      expect(a.confidence, 1.0);

      final b = st.entries[1];
      expect(b.date, DateTime(2026, 11, 10));
      expect(b.amount, -1234.56);
      expect(b.description, 'Aluguel - PIX ENVIADO FULANO DE TESTE');

      final c = st.entries[2];
      expect(c.date, DateTime(2026, 11, 15));
      expect(c.amount, -45.90);
      expect(c.description, 'PADARIA S&A FICTICIA');
      expect(c.raw, contains('TESTE-0003'));
    });
  });

  group('OFX 2.x (XML) de cartão', () {
    late ParsedStatement st;
    setUpAll(() => st = OfxParser.parse(_fixture('ofx2_cartao.ofx')));

    test('cartão: compra negativa, pagamento positivo, total positivo', () {
      expect(st.kind, StatementKind.creditCard);
      expect(st.entries, hasLength(4));
      expect(st.entries.map((e) => e.amount), [-23.45, -100.0, 500.0, -12.0]);
      expect(st.closingBalance, closeTo(135.45, 1e-9));
      expect(st.openingBalance, isNull);
      expect(st.accountHint, '9876');
      expect(st.periodStart, DateTime(2026, 11, 3));
      expect(st.periodEnd, DateTime(2026, 12, 3));
    });

    test('parcela no MEMO vira installment', () {
      final p = st.entries[1];
      expect(p.installment, 3);
      expect(p.installments, 10);
    });

    test('acentos preservados', () {
      expect(st.entries[3].description, 'Café da Esquina Fictício');
    });
  });

  group('decodeOfxBytes', () {
    test('CHARSET:1252 com bytes latin1', () {
      final text = _fixture('ofx1_conta.ofx').replaceFirst('PADARIA S&amp;A FICTICIA', 'PADARIA SÃO JOÃO');
      final bytes = latin1.encode(text);
      final st = OfxParser.parse(decodeOfxBytes(bytes));
      expect(st.entries[2].description, 'PADARIA SÃO JOÃO');
    });

    test('CP1252: aspas curvas e travessão (0x93/0x94/0x96)', () {
      final head = latin1.encode(_fixture('ofx1_conta.ofx').replaceFirst('PADARIA S&amp;A FICTICIA', 'X'));
      final idx = _indexOf(head, ascii.encode('<MEMO>X'));
      final bytes = [...head.sublist(0, idx + 6), 0x93, 0x41, 0x94, 0x20, 0x96, 0x20, 0x80, ...head.sublist(idx + 7)];
      final st = OfxParser.parse(decodeOfxBytes(bytes));
      expect(st.entries[2].description, '“A” – €');
    });

    test('UTF-8 declarado no XML e BOM', () {
      final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode(_fixture('ofx2_cartao.ofx'))];
      final st = OfxParser.parse(decodeOfxBytes(bytes));
      expect(st.entries[3].description, 'Café da Esquina Fictício');
    });

    test('cabeçalho diz 1252 mas os bytes são UTF-8 válido: usa UTF-8', () {
      final text = _fixture('ofx1_conta.ofx').replaceFirst('PADARIA S&amp;A FICTICIA', 'PADARIA SÃO JOÃO');
      final st = OfxParser.parse(decodeOfxBytes(utf8.encode(text)));
      expect(st.entries[2].description, 'PADARIA SÃO JOÃO');
    });
  });

  group('erros e casos de borda', () {
    test('arquivo que não é OFX', () {
      expect(
        () => OfxParser.parse('Data,Valor,Descrição\n01/11/2026,10.00,x'),
        throwsA(isA<StatementParseException>().having((e) => e.message, 'message', contains('OFX'))),
      );
      expect(() => OfxParser.parse(''), throwsA(isA<StatementParseException>()));
    });

    test('OFX sem movimentos e sem saldo', () {
      const s = 'OFXHEADER:100\nDATA:OFXSGML\n\n<OFX><BANKMSGSRSV1><STMTTRNRS><STMTRS>'
          '<BANKTRANLIST><DTSTART>20261101<DTEND>20261130</BANKTRANLIST></STMTRS></STMTTRNRS></BANKMSGSRSV1></OFX>';
      final st = OfxParser.parse(s);
      expect(st.entries, isEmpty);
      expect(st.openingBalance, isNull);
      expect(st.closingBalance, isNull);
    });

    test('movimento com data ou valor ilegível vira aviso, não exceção', () {
      final txt = _fixture('ofx1_conta.ofx').replaceFirst('<TRNAMT>-45.90', '<TRNAMT>abc');
      final st = OfxParser.parse(txt);
      expect(st.entries, hasLength(2));
      expect(st.warnings.single, contains('TESTE-0003'));
      // Sem todos os movimentos, o saldo anterior calculado seria falso.
      expect(st.openingBalance, isNull);
    });

    test('parseOfxDate', () {
      expect(parseOfxDate('20261115120000[-3:BRT]'), DateTime(2026, 11, 15));
      expect(parseOfxDate('20261115'), DateTime(2026, 11, 15));
      expect(parseOfxDate('20261115093000.123[-03:EST]'), DateTime(2026, 11, 15));
      expect(parseOfxDate('20261332'), isNull);
      expect(parseOfxDate('x'), isNull);
    });
  });
}

int _indexOf(List<int> hay, List<int> needle) {
  for (var i = 0; i <= hay.length - needle.length; i++) {
    var ok = true;
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return i;
  }
  return -1;
}
