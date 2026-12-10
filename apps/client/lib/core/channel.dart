import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The release channel the app was built for, set with
/// `--dart-define=MEMUKI_CHANNEL=<channel>`: dev, preview, beta, rc, or
/// release. Empty for local builds.
const appChannel = String.fromEnvironment('MEMUKI_CHANNEL');

/// Whether this build keeps its data apart from the others. Preview builds
/// come from branches and replace the installed app (one identity per
/// platform), so their own data keeps migrations that may never ship away
/// from the database the builds of main (dev, beta, rc, release) share.
const separateData = appChannel == 'preview';

/// Prefixed to preference and secure-storage keys of a [separateData] build.
const channelPrefix = separateData ? '$appChannel.' : '';

/// The application support directory, or a folder in it named after the
/// channel for a [separateData] build.
Future<Directory> appSupportDirectory() async {
  final base = await getApplicationSupportDirectory();
  if (!separateData) return base;
  return Directory(p.join(base.path, appChannel)).create(recursive: true);
}
