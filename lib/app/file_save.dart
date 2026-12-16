import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// O `downloadFileFromBytes` do APP: no celular, "baixar" é a folha de compartilhar (salvar em
/// Arquivos, mandar etc.). Erro do sistema sobe para quem chamou mostrar a mensagem dele.
Future<void> saveBytes(Uint8List bytes, String fileName, String mimeType) => SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
      fileNameOverrides: [fileName],
    ));
