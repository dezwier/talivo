import 'package:archipelago/src/features/dictionary/domain/flashcard_export.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/flashcard_exports_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/export_flashcards_drawer.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/flashcard_exports_sheet.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';
import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import '../../support/pump_app.dart';

Map<String, dynamic> _json(String status, {Map<String, dynamic>? progress, Map<String, dynamic>? extra}) => {
      'id': 'e-$status',
      'status': status,
      'created_at': '2026-12-12T10:00:00Z',
      'card_count': 1200,
      'filename': 'talivo-flashcards-nl-en-a7-2026-12-12.pdf',
      'language_front': 'nl',
      'language_back': 'en',
      'arrange_for_a4': false,
      'progress': progress,
      ...?extra,
    };

void main() {
  test('an export notification carries the export and its card count', () {
    final item = UserNotificationItem.fromJson({
      'id': 9,
      'type': 'flashcard_export_ready',
      'flashcard_export_id': 'abc-123',
      'batch_count': 40,
      'read': false,
      'created_at': '2026-12-12T08:00:00Z',
    });
    expect(item.isFlashcardExport && item.isFlashcardExportReady, isTrue);
    expect(item.flashcardExportId, 'abc-123');
    expect(item.batchCount, 40);
    expect(UserNotificationItem.fromJson(item.toJson()).flashcardExportId, 'abc-123');
  });

  group('FlashcardExport', () {
    test('parses a ready export', () {
      final e = FlashcardExport.fromJson(_json('ready', extra: {
        'printed_count': 1198,
        'page_count': 2396,
        'file_size': 150 * 1024 * 1024,
        'expires_at': '2027-01-11T10:00:00Z',
      }));
      expect(e.status, FlashcardExportStatus.ready);
      expect(e.isActive, isFalse);
      expect(e.printedCount, 1198);
      expect(e.fraction, isNull);
      expect(e.expiresAt, isNotNull);
      expect(e.landscape, isFalse);
      expect(FlashcardExport.fromJson(_json('ready', extra: {'landscape': true})).landscape, isTrue);
    });

    test('progress moves through preparing, printing and saving', () {
      double? at(String stage, int done) => FlashcardExport.fromJson(_json('running',
          progress: {'stage': stage, 'cards_done': done, 'cards_total': 1000})).fraction;
      expect(at('preparing', 500), closeTo(0.1, 1e-9));
      expect(at('printing', 0), closeTo(0.2, 1e-9));
      expect(at('printing', 1000), closeTo(0.95, 1e-9));
      expect(at('saving', 1000), closeTo(0.97, 1e-9));
      expect(FlashcardExport.fromJson(_json('queued')).fraction, isNull);
    });

    test('an unknown status reads as failed; the list has the server cap', () {
      expect(FlashcardExport.fromJson(_json('weird')).status, FlashcardExportStatus.failed);
      final list = FlashcardExportList.fromJson({'items': [_json('expired')]});
      expect(list.items.single.status, FlashcardExportStatus.expired);
      expect(list.maxCards, 1500);
    });
  });

  group('FlashcardExportsSheet', () {
    tearDown(() => FlashcardExportsController.instance.debugSetItems(const []));

    testWidgets('shows each export with what can be done with it', (tester) async {
      FlashcardExportsController.instance.debugSetItems([
        FlashcardExport.fromJson(_json('running',
            progress: {'stage': 'printing', 'cards_done': 96, 'cards_total': 1200})),
        FlashcardExport.fromJson(_json('ready', extra: {'file_size': 3 * 1024 * 1024, 'page_count': 24})),
        FlashcardExport.fromJson(_json('expired')),
        FlashcardExport.fromJson(_json('failed')),
      ]);
      await pumpLocalizedApp(
        tester,
        const SizedBox(height: 900, child: FlashcardExportsSheet(loadOnOpen: false)),
        size: const Size(500, 1000),
        locale: const Locale('en'),
      );
      await tester.pump();

      expect(find.text('Flashcard exports'), findsOneWidget);
      expect(find.text('Printing 96 of 1200'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      expect(find.textContaining('3.0 MB · 24 pages'), findsOneWidget);
      expect(find.text('Export again'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.textContaining('kept for 7 days'), findsOneWidget);
    });

    testWidgets('an export names its topic and says when it was made, with the time', (tester) async {
      FlashcardExportsController.instance.debugSetItems([
        FlashcardExport.fromJson(_json('ready', extra: {'topic': 'A1.1 Vocab', 'page_count': 24})),
      ]);
      await pumpLocalizedApp(
        tester,
        const SizedBox(height: 900, child: FlashcardExportsSheet(loadOnOpen: false)),
        size: const Size(500, 1000),
        locale: const Locale('en'),
      );
      await tester.pump();

      expect(find.text('A1.1 Vocab'), findsOneWidget);
      // As printed: the native language (the request's back) first, then the learning one.
      final flags = tester.widgetList<LanguageFlagWidget>(find.byType(LanguageFlagWidget)).toList();
      expect([for (final f in flags) f.languageCode], ['en', 'nl']);
      final made = DateTime.parse('2026-12-12T10:00:00Z').toLocal();
      expect(find.text(DateFormat.yMMMd('en').add_jm().format(made)), findsOneWidget);
    });

    testWidgets('a landscape export says so', (tester) async {
      FlashcardExportsController.instance.debugSetItems([
        FlashcardExport.fromJson(_json('ready', extra: {'landscape': true, 'page_count': 24})),
      ]);
      await pumpLocalizedApp(
        tester,
        const SizedBox(height: 900, child: FlashcardExportsSheet(loadOnOpen: false)),
        size: const Size(500, 1000),
        locale: const Locale('en'),
      );
      await tester.pump();
      expect(find.text('1200 cards · A7 · landscape'), findsOneWidget);
    });

    testWidgets('says so when there are none', (tester) async {
      FlashcardExportsController.instance.debugSetItems(const []);
      await pumpLocalizedApp(
        tester,
        const SizedBox(height: 900, child: FlashcardExportsSheet(loadOnOpen: false)),
        size: const Size(500, 1000),
        locale: const Locale('en'),
      );
      await tester.pump();
      expect(find.textContaining('No exports yet'), findsOneWidget);
    });
  });

  group('ExportFlashcardsDrawer', () {
    Future<void> pumpDrawer(WidgetTester tester, ExportConceptIds cards) async {
      await pumpLocalizedApp(
        tester,
        SizedBox(
          height: 1400,
          child: ExportFlashcardsDrawer(
            fetchConceptIds: () async => cards,
            nativeLanguageCode: 'en',
            learningLanguageCode: 'nl',
            allLanguages: const [],
          ),
        ),
        size: const Size(500, 1500),
        locale: const Locale('en'),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('counts the cards and exports them', (tester) async {
      await pumpDrawer(tester, (ids: List.generate(40, (i) => i + 1), total: 40));
      expect(find.text('40 cards'), findsOneWidget);
      expect(find.text('Export 40 cards'), findsOneWidget);
      expect(find.textContaining('The first'), findsNothing);
      expect(find.text('Single cards · A7'), findsOneWidget);
      expect(find.text('A4 sheets'), findsOneWidget);
    });

    testWidgets('landscape cards are on by default and can be turned off', (tester) async {
      await pumpDrawer(tester, (ids: List.generate(40, (i) => i + 1), total: 40));
      final landscape = find.ancestor(of: find.text('Landscape cards'), matching: find.byType(InkWell)).first;
      Switch toggle() => tester.widget<Switch>(find.descendant(of: landscape, matching: find.byType(Switch)));
      expect(toggle().value, isTrue);
      expect(find.byIcon(Icons.crop_landscape), findsOneWidget);

      await tester.tap(find.text('Landscape cards'));
      await tester.pump();
      expect(toggle().value, isFalse);
      expect(find.byIcon(Icons.crop_portrait), findsOneWidget);
    });

    testWidgets('a free user gets the same design options: A4 sheets and the title card', (tester) async {
      var premiumOpened = 0;
      await pumpLocalizedApp(
        tester,
        SizedBox(
          height: 1400,
          child: ExportFlashcardsDrawer(
            fetchConceptIds: () async => (ids: List.generate(40, (i) => i + 1), total: 40),
            nativeLanguageCode: 'en',
            learningLanguageCode: 'nl',
            allLanguages: const [],
            isSubscriber: false,
            onOpenPremiumDrawer: () => premiumOpened++,
          ),
        ),
        size: const Size(500, 1500),
        locale: const Locale('en'),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byIcon(Icons.lock_outline), findsNothing);
      final titleRow = find.ancestor(of: find.text('Add title and end card'), matching: find.byType(InkWell)).first;
      final titleSwitch = tester.widget<Switch>(find.descendant(of: titleRow, matching: find.byType(Switch)));
      expect(titleSwitch.value, isTrue);
      expect(titleSwitch.onChanged, isNotNull);

      await tester.tap(find.text('A4 sheets'));
      await tester.pump();
      expect(premiumOpened, 0);
      expect(find.textContaining('custom card design'), findsNothing);
    });

    testWidgets('past the cap it says only the first 1500 go', (tester) async {
      await pumpDrawer(tester, (ids: List.generate(1500, (i) => i + 1), total: 2340));
      expect(find.text('1500 cards'), findsOneWidget);
      expect(find.text('Your filters match 2340 cards. The first 1500 are exported.'), findsOneWidget);
      expect(find.text('Export 1500 cards'), findsOneWidget);
    });
  });
}
