import 'package:lfd_analytics/lfd_analytics.dart';

import 'package:archipelago/src/core/api/api_client.dart';

/// How Talivo is used (shared lfd_analytics, learnfromdata shared/analytics/SPEC.md):
/// `app_open` and the few steps the phone sees; the rest is recorded by the API.
/// Off in debug builds.
final LfdAnalytics analytics = LfdAnalytics(
  send: (body) => ApiClient().post('/analytics/events', body: body),
);
