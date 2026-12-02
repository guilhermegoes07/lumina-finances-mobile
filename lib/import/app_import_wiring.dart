import 'dart:io';

import 'package:image_picker/image_picker.dart';

import '../screens/import/import_screen.dart';
import 'import_service.dart';
import 'text_extraction.dart';

/// Liga a importação do app à extração de texto no aparelho (PDF via pdfrx,
/// OCR via Apple Vision / ML Kit) e à câmera/galeria no celular.
void wireAppImport() {
  final extractor = DeviceTextExtractor();
  appImportService = () => ImportService(
        pdfText: (path, {password}) =>
            extractor.fromPdf(path, password: password),
        imageText: (path, {password}) => extractor.fromImage(path),
      );
  if (Platform.isIOS || Platform.isAndroid) {
    appPhotoPicker = ({required bool camera}) async {
      final f = await ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 95,
      );
      return f?.path;
    };
  }
}
