import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Arquivo escolhido no aparelho (o `IBrowserFile` do `InputFile`): nome, tamanho e os bytes
/// sob demanda, para recusar pelo tamanho antes de ler 100 MB na memória.
typedef PickedFile = ({String name, int size, Future<Uint8List> Function() read});

/// Seletor de arquivo das telas do catálogo: injetável para os testes. Nulo = cancelado.
typedef CatalogPicker = Future<PickedFile?> Function(FileType type);

Future<PickedFile?> pickCatalogFile(FileType type) async {
  final file = await FilePicker.pickFile(type: type);
  if (file == null) return null;
  return (name: file.name, size: await file.length() ?? 0, read: () => file.xFile.readAsBytes());
}

/// `Path.GetExtension(nome).ToLowerInvariant()`: ".json", ou vazio sem ponto.
String fileExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot).toLowerCase();
}
