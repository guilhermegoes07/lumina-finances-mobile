import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../import/csv_parser.dart';
import '../../import/import_service.dart';
import '../../import/statement_model.dart';
import '../../import/statement_parse_exception.dart';
import '../../import/text_extraction.dart';
import '../../models/bank_account_model.dart';
import '../../security/app_lock_controller.dart';
import '../../theme/app_theme.dart';
import '../../widgets/responsive.dart';
import 'csv_mapping_screen.dart';
import 'review_screen.dart';

/// Origem da foto (câmera ou galeria). Injetável para o app ligar o
/// image_picker sem a tela depender do plugin.
typedef PhotoPicker = Future<String?> Function({required bool camera});

/// Seletor de foto do app (ligado no main quando a plataforma suporta).
PhotoPicker? appPhotoPicker;

/// Entrada da importação: escolher conta e arquivo (OFX, CSV, PDF) ou foto.
/// Tudo é lido no aparelho.
class ImportScreen extends StatefulWidget {
  const ImportScreen({
    super.key,
    required this.service,
    this.photoPicker,
    this.accountId,
  });

  final ImportService service;
  final PhotoPicker? photoPicker;
  final String? accountId;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  String? _accountId;
  bool _lendo = false;

  @override
  void initState() {
    super.initState();
    _accountId = widget.accountId;
  }

  void _erro(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(appSnackBar(context, msg, kind: AppFeedback.error));
  }

  Future<void> _escolherArquivo() async {
    final picked = await AppLockController.suspend(
      () => FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'ofx', 'qfx', 'csv', 'tsv', 'txt', 'pdf', 'jpg', 'jpeg', 'png', 'heic'
        ],
      ),
    );
    final path = picked?.files.single.path;
    if (path != null) await _ler(path, picked!.files.single.name);
  }

  Future<void> _foto(bool camera) async {
    final picker = widget.photoPicker;
    if (picker == null) return;
    final path = await AppLockController.suspend(() => picker(camera: camera));
    if (path != null) await _ler(path, camera ? 'Foto do extrato' : 'Imagem do extrato');
  }

  Future<String?> _pedirSenha() async {
    final c = TextEditingController();
    final senha = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PDF com senha'),
        content: TextField(
          controller: c,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(
              labelText: 'Senha do arquivo',
),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('Abrir')),
        ],
      ),
    );
    return senha;
  }

  Future<void> _ler(String path, String nome, {String? password}) async {
    setState(() => _lendo = true);
    ParsedStatement? s;
    try {
      s = await widget.service.parseFile(path, password: password);
    } on StatementParseException catch (e) {
      if (importKindOf(path) == ImportFileKind.csv) {
        s = await _csvManual(path);
      } else {
        _erro(e.message);
      }
    } on TextExtractionException catch (e) {
      if (e.needsPassword) {
        if (mounted) setState(() => _lendo = false);
        if (e.kind == TextExtractionError.wrongPassword) _erro(e.message);
        final senha = await _pedirSenha();
        if (senha != null && senha.isNotEmpty) {
          return _ler(path, nome, password: senha);
        }
      } else {
        _erro(e.message);
      }
    } catch (e) {
      _erro(userMessageFor(e));
    } finally {
      if (mounted) setState(() => _lendo = false);
    }
    if (s == null || !mounted) return;
    final hooks = await ImportService.reviewHooks();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ImportReviewScreen(
          statement: s!,
          label: nome,
          hooks: hooks,
          accountId: _accountId,
        ),
      ),
    );
  }

  Future<ParsedStatement?> _csvManual(String path) async {
    final text = decodeCsvBytes(await File(path).readAsBytes());
    if (!mounted) return null;
    final m = await Navigator.push<CsvColumnMapping>(
      context,
      MaterialPageRoute(builder: (_) => CsvMappingScreen(text: text)),
    );
    if (m == null) return null;
    try {
      final s = widget.service.parseCsv(text, mapping: m);
      await ImportService.saveCsvMapping(text, m);
      return s;
    } on StatementParseException catch (e) {
      _erro(e.message);
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final contas =
        Provider.of<BankAccountModel?>(context)?.accounts ?? const [];
    final temFoto = widget.photoPicker != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Importar extrato')),
      body: ResponsiveCenter(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Text(
              'O arquivo é lido só neste aparelho. Antes de gravar você revisa '
              'cada lançamento.',
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (contas.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              DropdownButtonFormField<String?>(
                value: contas.any((a) => a.id == _accountId) ? _accountId : null,
                decoration: const InputDecoration(labelText: 'Conta do extrato'),
                items: [
                  const DropdownMenuItem<String?>(
                      value: null, child: Text('Nenhuma')),
                  for (final a in contas)
                    DropdownMenuItem<String?>(
                        value: a.id, child: Text('${a.name} · ${a.bankName}')),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            if (_lendo)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Column(children: [
                  CircularProgressIndicator(),
                  SizedBox(height: AppSpacing.md),
                  Text('Lendo o extrato no aparelho…'),
                ]),
              )
            else ...[
              _Opcao(
                icon: Icons.description_outlined,
                titulo: 'Arquivo do banco',
                texto: 'OFX, CSV ou PDF baixado do app do banco. É o jeito mais '
                    'preciso: os valores vêm exatos.',
                onTap: _escolherArquivo,
              ),
              if (temFoto) ...[
                _Opcao(
                  icon: Icons.photo_camera_outlined,
                  titulo: 'Fotografar extrato',
                  texto: 'Tire uma foto do extrato impresso ou da tela.',
                  onTap: () => _foto(true),
                ),
                _Opcao(
                  icon: Icons.photo_library_outlined,
                  titulo: 'Escolher print ou foto',
                  texto: 'Use um print do app do banco ou uma foto já tirada.',
                  onTap: () => _foto(false),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Leitura testada com modelos de extrato do Nubank e do Itaú '
                'montados a partir do layout público. Se algo vier errado, '
                'corrija na revisão.',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Opcao extends StatelessWidget {
  const _Opcao(
      {required this.icon,
      required this.titulo,
      required this.texto,
      required this.onTap});
  final IconData icon;
  final String titulo;
  final String texto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: ListTile(
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(titulo),
        subtitle: Text(texto),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

/// Mensagem amigável para erros de leitura (sem detalhe técnico).
String userMessageFor(Object e) =>
    'Não foi possível ler o arquivo. Tente outro formato.';
