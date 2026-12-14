import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/bid.dart';
import 'package:chamba/presentation/screens/worker_my_jobs_screen.dart';
import 'package:chamba/presentation/state/app_state.dart';

void main() {
  testWidgets('El técnico ve la contraoferta y la acepta desde Mis Trabajos (320px)',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final appState = AppState(useMockData: true)..switchRole(UserRole.worker);
    final job = appState.publishedJobForTest();
    await appState.submitBid(
      jobId: job,
      amount: 50,
      etaMinutes: 20,
      message: 'Puedo ir hoy',
    );
    final bid = appState.jobs.firstWhere((j) => j.id == job).bids.last;
    await appState.counterBid(jobId: job, bidId: bid.id, counterAmount: 45);

    await tester.pumpWidget(MaterialApp(home: WorkerMyJobsScreen(appState: appState)));
    await tester.tap(find.textContaining('Negociando'));
    await tester.pumpAndSettle();

    expect(find.text('El cliente propone S/ 45 (tu oferta: S/ 50)'), findsOneWidget);
    final accept = find.text('Aceptar S/ 45');
    await tester.ensureVisible(accept);
    await tester.pumpAndSettle();
    await tester.tap(accept);
    await tester.pumpAndSettle();

    final updated = appState.jobs
        .firstWhere((j) => j.id == job)
        .bids
        .firstWhere((b) => b.id == bid.id);
    expect(updated.amount, 45);
    expect(updated.counterAmount, isNull);
    expect(updated.status, BidStatus.pending);
    expect(tester.takeException(), isNull);
    appState.dispose();
  });
}

extension on AppState {
  String publishedJobForTest() => createJobRequest(
        title: 'Fuga en el lavadero de la cocina',
        categoryId: 'gasfiteria',
        categoryName: 'Gasfitería',
        description: 'Gotea bajo el lavadero',
        budget: 50,
        district: 'Chiclayo',
        address: 'Av. Balta 100',
        urgency: 'Hoy',
      ).id;
}
