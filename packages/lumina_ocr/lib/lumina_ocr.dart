/// Plugin nativo de OCR do Lumina (Apple Vision / ML Kit, só no aparelho).
///
/// O código Dart que fala com ele mora no app, em
/// `lib/import/text_extraction.dart`; aqui fica só o nome do canal, para os
/// dois lados não divergirem.
library;

/// Canal de método registrado pelo plugin nas três plataformas.
const String luminaOcrChannelName = 'lumina/ocr';
