import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The release channel the app was built for, set with
/// `--dart-define=MEMUKI_CHANNEL=<channel>`: dev, preview, beta, rc, or
/// release. Empty for local builds.
const appChannel = String.fromEnvironment('MEMUKI_CHANNEL');

/// Whether this build keeps its data apart from beta and release. Dev and
/// preview builds replace the installed app (one identity per platform), so
/// their own data keeps their migrations away from beta's database, which a
/// newer schema would lock out.
const separateData = appChannel == 'dev' || appChannel == 'preview';

/// Prefixed to preference and secure-storage keys of a [separateData] build.
const channelPrefix = separateData ? '$appChannel.' : '';

/// The application support directory, or a folder in it named after the
/// channel for a [separateData] build.
Future<Directory> appSupportDirectory() async {
  final base = await getApplicationSupportDirectory();
  if (!separateData) return base;
  return Directory(p.join(base.path, appChannel)).create(recursive: true);
}
