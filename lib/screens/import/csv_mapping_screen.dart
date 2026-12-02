import 'package:flutter/material.dart';

import '../../import/csv_parser.dart';
import '../../theme/app_theme.dart';
import '../../widgets/responsive.dart';

/// Quando o CSV não é reconhecido: o usuário aponta as colunas. O app guarda
/// o mapeamento pelo cabeçalho e não pergunta de novo para o mesmo banco.
class CsvMappingScreen extends StatefulWidget {
  const CsvMappingScreen({super.key, required this.text});
  final String text;

  @override
  State<CsvMappingScreen> createState() => _CsvMappingScreenState();
}

class _CsvMappingScreenState extends State<CsvMappingScreen> {
  late final List<List<String>> _rows = CsvParser.parseRows(widget.text);
  int? _data;
  int? _descricao;
  int? _valor;
  int? _credito;
  int? _debito;
  bool _separado = false;
  bool _inverter = false;
  bool _cabecalho = true;
  String _formato = 'dd/MM/yyyy';

  static const _formatos = ['dd/MM/yyyy', 'dd/MM/yy', 'yyyy-MM-dd', 'MM/dd/yyyy'];

  List<String> get _header =>
      _rows.isEmpty ? const [] : _rows.first;

  String _rotulo(int i) {
    final h = _cabecalho && i < _header.length ? _header[i].trim() : '';
    final exemplo = _rows.length > 1 && i < _rows[1].length ? _rows[1][i] : '';
    return h.isNotEmpty ? '$h (ex.: $exemplo)' : 'Coluna ${i + 1} (ex.: $exemplo)';
  }

  Widget _campo(String label, int? valor, ValueChanged<int?> onChanged) {
    final n = _rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: DropdownButtonFormField<int?>(
        value: valor,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem<int?>(value: null, child: Text('—')),
          for (var i = 0; i < n; i++)
            DropdownMenuItem<int?>(
                value: i,
                child: Text(_rotulo(i), overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => setState(() => onChanged(v)),
      ),
    );
  }

  bool get _ok =>
      _data != null &&
      _descricao != null &&
      (_separado ? (_credito != null || _debito != null) : _valor != null);

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Colunas do CSV')),
      body: ResponsiveCenter(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Text('Não reconheci este arquivo. Diga onde está cada informação; '
                'da próxima vez o app lembra.', style: tt.bodyMedium),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _cabecalho,
              onChanged: (v) => setState(() => _cabecalho = v),
              title: const Text('A primeira linha é o cabeçalho'),
            ),
            _campo('Data', _data, (v) => _data = v),
            DropdownButtonFormField<String>(
              value: _formato,
              decoration: const InputDecoration(labelText: 'Formato da data'),
              items: [
                for (final f in _formatos)
                  DropdownMenuItem(value: f, child: Text(f)),
              ],
              onChanged: (v) => setState(() => _formato = v ?? _formato),
            ),
            const SizedBox(height: AppSpacing.md),
            _campo('Descrição', _descricao, (v) => _descricao = v),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _separado,
              onChanged: (v) => setState(() => _separado = v),
              title: const Text('Entradas e saídas em colunas separadas'),
            ),
            if (_separado) ...[
              _campo('Crédito (entradas)', _credito, (v) => _credito = v),
              _campo('Débito (saídas)', _debito, (v) => _debito = v),
            ] else
              _campo('Valor', _valor, (v) => _valor = v),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _inverter,
              onChanged: (v) => setState(() => _inverter = v),
              title: const Text('Gastos aparecem positivos (fatura de cartão)'),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: !_ok
                  ? null
                  : () => Navigator.pop(
                        context,
                        CsvColumnMapping(
                          dateColumn: _data!,
                          descriptionColumn: _descricao!,
                          amountColumn: _separado ? null : _valor,
                          creditColumn: _separado ? _credito : null,
                          debitColumn: _separado ? _debito : null,
                          dateFormat: _formato,
                          invertSign: _inverter,
                          hasHeader: _cabecalho,
                        ),
                      ),
              child: const Text('Continuar'),
            ),
          ],
        ),
      ),
    );
  }
}
