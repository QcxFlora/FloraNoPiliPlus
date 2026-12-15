import 'dart:async';

import 'package:PiliPlus/common/widgets/tv/tv_sliver_prefetch.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('TV sliver prefetch is early, frame-safe, and single flight', (
    tester,
  ) async {
    final loader = TvSliverPrefetch(leadItems: 6);
    final firstPage = List<int>.generate(20, (index) => index);
    final reply = Completer<void>();
    var calls = 0;
    var index = 4;
    var active = true;
    var hasMore = true;
    Future<void> pumpFeed() => tester.pumpWidget(
      TickerMode(
        enabled: active,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) {
              void observe(int at) => loader.observe(
                context,
                firstPage,
                at,
                canLoad: () => hasMore,
                load: () async {
                  if (++calls == 1) await reply.future;
                },
              );
              observe(index);
              observe(index + 1);
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );

    await pumpFeed();
    expect(calls, 0);
    index = 14;
    active = false;
    await pumpFeed();
    expect(calls, 0);
    active = true;
    await pumpFeed();
    expect(calls, 1);
    index++;
    await pumpFeed();
    expect(calls, 1);
    reply.complete();
    await tester.pump();
    await pumpFeed();
    expect(calls, 1, reason: 'an unchanged page does not loop');

    firstPage.addAll(List<int>.generate(20, (index) => 20 + index));
    index = 34;
    await pumpFeed();
    expect(calls, 2);
    hasMore = false;
    firstPage.add(40);
    await pumpFeed();
    expect(calls, 2);
  });
}
