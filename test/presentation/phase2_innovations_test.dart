import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/core/theme/app_theme.dart';
import 'package:chamba/core/widgets/price_dial_stepper.dart';
import 'package:chamba/presentation/state/app_state.dart';
import 'package:chamba/presentation/screens/post_job_screen.dart';
import 'package:chamba/presentation/screens/received_bids_screen.dart';
import 'package:chamba/presentation/screens/chat_screen.dart';

void main() {
  group('Fase 2 Innovation Tests', () {
    testWidgets(
      'PriceDialStepper changes Semáforo states based on price ratio',
      (tester) async {
        double currentPrice = 30.0;
        const double recommended = 50.0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  return PriceDialStepper(
                    currentPrice: currentPrice,
                    recommendedPrice: recommended,
                    onPriceChanged: (newVal) =>
                        setState(() => currentPrice = newVal),
                  );
                },
              ),
            ),
          ),
        );

        // Low price (< 85% of 50 = < 42.5): Baja probabilidad
        expect(
          find.text('Baja probabilidad • Pocos técnicos aceptarán'),
          findsOneWidget,
        );
        expect(find.text('PRECIO BAJO'), findsOneWidget);

        // Tap + until it reaches recommended fair price range (e.g. 50.0)
        await tester.tap(find.text('+S/.20'));
        await tester.pump();
        expect(currentPrice, equals(50.0));
        expect(
          find.text('Precio Justo en tu zona • Alta probabilidad'),
          findsOneWidget,
        );
        expect(find.text('PRECIO JUSTO IA'), findsOneWidget);

        // Tap + until it reaches priority destacada (> 125% of 50 = > 62.5)
        await tester.tap(find.text('+S/.20'));
        await tester.pump();
        expect(currentPrice, equals(70.0));
        expect(
          find.text('Oferta Destacada • Respuesta inmediata'),
          findsOneWidget,
        );
        expect(find.text('OFERTA DESTACADA'), findsOneWidget);
      },
    );

    testWidgets('PostJobScreen opens AI diagnosis sheet without test scenarios', (
      tester,
    ) async {
      final appState = AppState(useMockData: true);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: PostJobScreen(appState: appState),
        ),
      );
      await tester.pump();

      // Tap on AI Visual diagnosis hero card
      expect(find.text('✨ Diagnóstico Visual'), findsOneWidget);
      await tester.tap(find.text('✨ Diagnóstico Visual'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify sheet title and real capture options, without test scenarios
      expect(find.text('Diagnóstico Visual con IA'), findsOneWidget);
      expect(find.text('Tomar Foto'), findsOneWidget);
      expect(find.text('Galería'), findsOneWidget);
      expect(find.text('Tubería goteando bajo lavadero'), findsNothing);
      expect(find.text('Enchufe chispeando en pared'), findsNothing);
      expect(find.text('Puerta de madera trabada'), findsNothing);
    });

    testWidgets('ReceivedBidsScreen shows filters and voice note player', (
      tester,
    ) async {
      final appState = AppState(useMockData: true);
      final job = appState.jobs.firstWhere((j) => j.id == 'job-101');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ReceivedBidsScreen(appState: appState, job: job),
        ),
      );
      await tester.pump();

      // Check quick filter chips
      expect(find.text('⭐ Mejor calificados'), findsOneWidget);
      expect(find.text('⚡ Más rápidos'), findsOneWidget);
      expect(find.text('💰 Precio más bajo'), findsOneWidget);

      // Check that voice note banner & inclusion chips are displayed
      expect(find.text('Nota de Voz del Técnico'), findsWidgets);
      expect(find.text('✓ Incluye materiales'), findsWidgets);
    });

    testWidgets(
      'ChatScreen renders without invented mock counteroffer messages',
      (tester) async {
        final appState = AppState(useMockData: true);
        appState.switchRole(UserRole.worker);
        final job = appState.jobs.firstWhere(
          (j) => j.workerId != null,
          orElse: () => appState.jobs.first,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: ChatScreen(appState: appState, job: job),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Escribe un mensaje...'), findsOneWidget);
        expect(find.text('PROPUESTA DE PRECIO'), findsNothing);
        expect(find.text('💲 Contraofertar'), findsNothing);
      },
    );

  });
}
