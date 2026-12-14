import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/bid.dart';
import 'package:chamba/presentation/screens/post_job_screen.dart';
import 'package:chamba/presentation/state/app_state.dart';
import 'package:chamba/presentation/widgets/bids/received_bid_card.dart';

void main() {
  testWidgets('L7: ReceivedBidCard shows S/ X + S/ 2 = S/ (X+2) and Acepta tu precio badge', (tester) async {
    final appState = AppState(useMockData: true);
    final worker = appState.workers.first;
    final matchingBid = Bid(
      id: 'b1',
      jobId: 'j1',
      workerId: 'w1',
      workerName: 'Carlos Mendoza',
      workerAvatar: 'CM',
      workerRating: 4.8,
      workerCompletedJobs: 15,
      isWorkerVerified: true,
      amount: 70,
      etaMinutes: 20,
      message: 'Voy al precio',
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ReceivedBidCard(
              bid: matchingBid,
              worker: worker,
              jobBudget: 70,
              isPlayingVoice: false,
              playbackSecond: 0,
              onViewProfile: () {},
              onToggleVoice: () {},
              onAccept: () {},
              onCounterOffer: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('S/ 70 + S/ 2 = S/ 72'), findsOneWidget);
    expect(find.textContaining('Acepta tu precio'), findsOneWidget);

    // Una contraoferta pendiente no cambia el precio: falta que el técnico acepte.
    final counteredBid = matchingBid.copyWith(counterAmount: 65);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ReceivedBidCard(
              bid: counteredBid,
              worker: worker,
              jobBudget: 70,
              isPlayingVoice: false,
              playbackSecond: 0,
              onViewProfile: () {},
              onToggleVoice: () {},
              onAccept: () {},
              onCounterOffer: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('S/ 70 + S/ 2 = S/ 72'), findsOneWidget);
    expect(find.text('Propusiste S/ 65 · esperando al técnico'), findsOneWidget);
    expect(find.textContaining('Acepta tu precio'), findsNothing);
    appState.dispose();
  });

  testWidgets('L7: PostJobScreen displays S/ 2.00 service fee notice', (tester) async {
    final appState = AppState(useMockData: true);
    await tester.pumpWidget(
      MaterialApp(
        home: PostJobScreen(appState: appState),
      ),
    );
    await tester.pump();
    expect(find.textContaining('tarifa de servicio de S/ 2.00'), findsOneWidget);
    appState.dispose();
  });
}
