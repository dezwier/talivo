import 'package:lfd_moderation/lfd_moderation.dart';

import 'package:archipelago/src/core/api/api_client.dart';

/// Reports use the shared lfd_moderation sheet; this is its API on [ApiClient].
/// See learnfromdata/shared/moderation/SPEC.md.
class ContentReportService {
  ContentReportService._();

  static final ReportApi api = ReportApi(
    get: (path, query) => ApiClient().get(path, queryParameters: query),
    getBytes: (path) => ApiClient().getBytes(path),
    postMultipart: (path, fields, {file, fileName}) => ApiClient().postMultipart(
      path,
      fields: fields,
      files: file == null
          ? null
          : {
              'screenshot': (bytes: file, filename: fileName ?? 'screenshot.jpg'),
            },
    ),
    delete: (path) => ApiClient().delete(path),
  );
}
