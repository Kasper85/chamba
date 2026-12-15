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
    testWidgets('muestra "Aún sin reseñas" solo cuando hay 0 reseñas y sin error', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WorkerReviewsSection(reviews: []),
            ),
          ),
        ),
      );

      expect(find.text('Reseñas de Clientes (0)'), findsOneWidget);
      expect(find.text('Aún sin reseñas'), findsOneWidget);
      expect(find.textContaining('Ver todas'), findsNothing);
    });

    testWidgets('muestra 3 reseñas sin botón Ver todas y omite comentarios vacíos', (tester) async {
      final reviews = WorkerReviewsSection.parseReviews([
        {
          'id': 'r1',
          'clientName': 'Ana P.',
          'rating': 5,
          'comment': 'Muy puntual',
          'createdAt': '2026-12-15T10:00:00Z',
        },
        {
          'id': 'r2',
          'clientName': '',
          'rating': 4,
          'comment': '',
          'createdAt': '2026-12-14T10:00:00Z',
        },
        {
          'id': 'r3',
          'clientName': 'Luis G.',
          'rating': 5,
          'comment': 'Buen servicio',
          'createdAt': '2026-12-13T10:00:00Z',
        },
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WorkerReviewsSection(reviews: reviews),
            ),
          ),
        ),
      );

      expect(find.text('Reseñas de Clientes (3)'), findsOneWidget);
      expect(find.text('Ana P.'), findsOneWidget);
      expect(find.text('Cliente'), findsOneWidget);
      expect(find.text('Cliente Verificado'), findsNothing);
      expect(find.text('Servicio calificado con estrellas.'), findsNothing);
      expect(find.text('Aún sin reseñas'), findsNothing);
      expect(find.textContaining('Ver todas'), findsNothing);
    });

    testWidgets('muestra 5 reseñas iniciales y "Ver todas (12)" que despliega las 12', (tester) async {
      final reviews = List.generate(
        12,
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

      expect(find.text('Reseñas de Clientes (12)'), findsOneWidget);
      expect(find.text('Cliente 1'), findsOneWidget);
      expect(find.text('Cliente 5'), findsOneWidget);
      expect(find.text('Cliente 6'), findsNothing);
      expect(find.text('Ver todas (12)'), findsOneWidget);

      await tester.ensureVisible(find.text('Ver todas (12)'));
      await tester.tap(find.text('Ver todas (12)'));
      await tester.pump();

      expect(find.text('Cliente 6'), findsOneWidget);
      expect(find.text('Cliente 12'), findsOneWidget);
      expect(find.text('Ver menos'), findsOneWidget);
    });

    testWidgets('muestra error con botón de reintento sin mostrar "Aún sin reseñas"', (tester) async {
      var retried = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WorkerReviewsSection(
                reviews: const [],
                errorMessage: 'No se pudieron cargar las reseñas.',
                onRetry: () => retried = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Aún sin reseñas'), findsNothing);
      expect(find.text('No se pudieron cargar las reseñas.'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);

      await tester.tap(find.text('Reintentar'));
      await tester.pump();

      expect(retried, isTrue);
    });
  });
}
