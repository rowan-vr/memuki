import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel.dart';

/// Whether the Developer destination and its tools are available: in debug
/// builds, and in dev and preview builds of any mode.
final developerToolsProvider = Provider<bool>(
  (ref) => kDebugMode || appChannel == 'dev' || appChannel == 'preview',
);
