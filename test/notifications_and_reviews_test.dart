import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/app_notification.dart';
import 'package:chamba/data/models/worker_profile.dart';
import 'package:chamba/presentation/screens/notifications_sheet.dart';
import 'package:chamba/presentation/state/app_state.dart';
import 'package:chamba/presentation/widgets/worker_reviews_section.dart';

void main() {
  group('NotificationsSheet', () {
    testWidgets('marca todas como leidas de inmediato sin cerrar el modal', (tester) async {
      final appState = AppState();
      appState.chatState.addNotification(
        AppNotification(
          id: 'notif-1',
          title: 'Nueva oferta recibida',
          body: 'Tienes una propuesta de S/ 50.',
          timestamp: DateTime.now(),
          icon: Icons.gavel,
        ),
      );
      expect(appState.unreadNotificationsCount, 1);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NotificationsSheet(appState: appState),
          ),
        ),
      );

      expect(find.text('Marcar leídas'), findsOneWidget);
      await tester.tap(find.text('Marcar leídas'));
      await tester.pump();

      expect(appState.unreadNotificationsCount, 0);
      expect(find.text('Marcar leídas'), findsNothing);
    });
  });

  group('WorkerReviewsSection', () {
    testWidgets('muestra 5 reseñas iniciales y permite desplegar todas si hay más', (tester) async {
      final reviews = List.generate(
        7,
        (i) => WorkerReview(
          id: 'rev-$i',
          clientName: 'Cliente ${i + 1}',
          rating: 5,
          comment: 'Comentario número ${i + 1}',
          date: '15/12/2026',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WorkerReviewsSection(reviews: reviews),
            ),
          ),
        ),
      );

      expect(find.text('Reseñas de Clientes (7)'), findsOneWidget);
      expect(find.text('Cliente 1'), findsOneWidget);
      expect(find.text('Cliente 5'), findsOneWidget);
      expect(find.text('Cliente 6'), findsNothing);
      expect(find.text('Ver todas las reseñas (7)'), findsOneWidget);

      await tester.ensureVisible(find.text('Ver todas las reseñas (7)'));
      await tester.tap(find.text('Ver todas las reseñas (7)'));
      await tester.pump();

      expect(find.text('Cliente 6'), findsOneWidget);
      expect(find.text('Cliente 7'), findsOneWidget);
      expect(find.text('Ver menos'), findsOneWidget);
    });
  });
}
