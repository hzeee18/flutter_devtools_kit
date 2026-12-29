import 'dart:io';

import 'package:flutter_devtools_kit/src/xray/cli/xray_cli.dart';

Future<void> main(List<String> args) async {
  exitCode = await XrayCli.run(args);
}
