import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/dictionary_filter_sheet_trailing_host.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/sheets/visibility_options_sheet.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

import '../../support/pump_app.dart';

void main() {
  // No connection: every request ends in a NetworkException.
  http.runWithClient(ApiClient.new, () => MockClient((_) async => throw http.ClientException('offline')));

  testWidgets('opened without a connection, the kept language scripts stay', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = Directory.systemTemp.createTempSync('trailing_host_test');
    ApiResponseCache.debugUseDirectory(root);
    addTearDown(() => root.deleteSync(recursive: true));
    final rows = [
      {'script_code': 'hira'},
      {'script_code': 'kana'},
    ];
    await ApiResponseCache.instance.set('filter_lang_scripts_v3_ja', 0, jsonEncode(rows));
    final file = File('${root.path}/0/filter_lang_scripts_v3_ja.json');
    final entry = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    entry['ts'] = DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
    file.writeAsStringSync(jsonEncode(entry));

    final auth = AuthProvider();
    final controller = DictionaryController(auth, kind: CardKind.words);
    addTearDown(auth.dispose);
    addTearDown(controller.dispose);
    final scriptCodes = FilterSheetPendingScriptCodes({});
    await pumpLocalizedApp(
      tester,
      DictionaryFilterSheetTrailingHost(
        learningLanguageCode: 'ja',
        scriptCodes: scriptCodes,
        controller: controller,
        visibilityContentKey: GlobalKey<VisibilityOptionsContentState>(),
      ),
      scrollable: true,
    );
    // Past the retries of the failing request.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 5));
    }

    final kept = await ApiResponseCache.instance.get('filter_lang_scripts_v3_ja', 0);
    expect(jsonDecode(kept!), rows);
    expect(scriptCodes.codes, {'hira', 'kana'});
  });
}
