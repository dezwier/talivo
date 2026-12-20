import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_scroll_view.dart';

import '../../support/pump_app.dart';

const _cards = ValueKey('cards');
const _chart = ValueKey('chart');
const _action = ValueKey('action');
const _footer = ValueKey('footer');

Future<void> _pump(WidgetTester tester, {double cardsHeight = 200, Size size = const Size(390, 700)}) async {
  final controller = ScrollController();
  addTearDown(controller.dispose);
  await pumpLocalizedApp(
    tester,
    LearnHubScrollView(
      controller: controller,
      scrollKey: 'hub',
      child: LearnHubLayout(
        sessionCards: SizedBox(key: _cards, height: cardsHeight),
        chart: const ColoredBox(key: _chart, color: Colors.blue),
        chartAction: const SizedBox(key: _action, width: 30, height: 30),
        footer: const [SizedBox(key: _footer, height: 24)],
      ),
    ),
    size: size,
  );
  await tester.pumpAndSettle();
}

double _chartHeight(WidgetTester tester) => tester.getSize(find.byKey(_chart)).height;

void main() {
  testWidgets('the bins card fills the screen the rest leaves', (tester) async {
    await _pump(tester);
    final view = tester.getRect(find.byKey(const ValueKey('hub')));
    expect(tester.getBottomLeft(find.byKey(_footer)).dy, moreOrLessEquals(view.bottom, epsilon: 1));
    final list = tester.widget<SingleChildScrollView>(find.byKey(const ValueKey('hub')));
    expect(list.controller!.position.maxScrollExtent, 0);
  });

  testWidgets('the today card on top, the chart under it gives up the room it takes', (tester) async {
    await _pump(tester);
    final without = _chartHeight(tester);
    await _pump(tester, cardsHeight: 260);
    expect(tester.getTopLeft(find.byKey(_chart)).dy, greaterThan(tester.getBottomLeft(find.byKey(_cards)).dy));
    expect(_chartHeight(tester), moreOrLessEquals(without - 60));
  });

  testWidgets('the chart keeps its minimum on a short screen, and the hub scrolls', (tester) async {
    await _pump(tester, cardsHeight: 500, size: const Size(390, 600));
    expect(_chartHeight(tester), greaterThanOrEqualTo(LearnHubLayout.chartMinHeight - 2));
    final list = tester.widget<SingleChildScrollView>(find.byKey(const ValueKey('hub')));
    expect(list.controller!.position.maxScrollExtent, greaterThan(0));
  });

  testWidgets('the chart action is in the bins card', (tester) async {
    await _pump(tester);
    final card = tester.getRect(find.byKey(LearnHubLayout.binsCardKey));
    expect(card.contains(tester.getCenter(find.byKey(_action))), isTrue);
    expect(card.contains(tester.getCenter(find.byKey(_chart))), isTrue);
  });

  testWidgets('on a tall screen the bins card still fills it, however tall', (tester) async {
    await _pump(tester, size: const Size(390, 1400));
    final view = tester.getRect(find.byKey(const ValueKey('hub')));
    expect(_chartHeight(tester), greaterThan(900));
    expect(tester.getBottomLeft(find.byKey(_footer)).dy, moreOrLessEquals(view.bottom, epsilon: 1));
  });
}
