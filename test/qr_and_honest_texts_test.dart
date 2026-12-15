import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/job_request.dart';
import 'package:chamba/data/models/worker_profile.dart';
import 'package:chamba/presentation/screens/send_bid_screen.dart';
import 'package:chamba/presentation/screens/worker_profile_detail_screen.dart';
import 'package:chamba/presentation/state/app_state.dart';
import 'package:chamba/presentation/widgets/post_job/ai_scanning_modal_dialog.dart';
import 'package:chamba/presentation/widgets/topup_wallet_sheet.dart';

void main() {
  group('Task 05 - Carga QR honesta y textos fijos honestos', () {
    testWidgets('TopupWalletSheet muestra botón sin Validar y aviso honesto', (tester) async {
      final appState = AppState();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showTopupWalletSheet(context, appState: appState),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      expect(find.text('Ya pagué · Acreditar saldo'), findsOneWidget);
      expect(find.textContaining('Validar'), findsNothing);
      expect(
        find.text('El pago no se verifica automáticamente; Soporte puede revisarlo.'),
        findsOneWidget,
      );
    });

    testWidgets('AiScanningModalDialog no afirma modelo con 98% de precisión', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AiScanningModalDialog(
              scenarioName: 'Gasfitería',
              icon: Icons.plumbing,
              accentColor: Color(0xFF173B4D),
            ),
          ),
        ),
      );

      expect(find.textContaining('98%'), findsNothing);
      expect(find.textContaining('Modelo Lambayeque'), findsNothing);
      expect(find.text('Clasificación por palabras clave'), findsOneWidget);
    });

    testWidgets('WorkerProfileDetailScreen muestra zona real sin radio ni distritos inventados', (tester) async {
      const worker = WorkerProfile(
        id: 'wp-real-1',
        name: 'Carlos Mendoza',
        avatarInitials: 'CM',
        rating: 4.8,
        completedJobs: 10,
        isVerified: false,
        skills: ['Gasfitería'],
        bio: 'Técnico en Pimentel',
        baseRate: 0,
        serviceRadiusKm: 15,
        district: 'Pimentel',
        phone: '',
        dni: '',
        experienceYears: 0,
        isIdVerified: false,
        hasCleanRecord: false,
        offersWarranty: false,
        isRealBackendWorker: true,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: WorkerProfileDetailScreen(worker: worker),
        ),
      );
      await tester.pump();

      expect(find.text('Zona de servicio: Pimentel'), findsOneWidget);
      expect(find.text('Radio de cobertura: 15 km'), findsNothing);
      expect(
        find.text('Chiclayo, La Victoria, José Leonardo Ortiz, Pimentel'),
        findsNothing,
      );
    });

    testWidgets('SendBidScreen muestra Offline cuando no hay socket y comisión exacta al centavo', (tester) async {
      final appState = AppState();
      final job = JobRequest(
        id: 'job-1',
        title: 'Reparación de caño',
        categoryId: 'plumbing',
        categoryName: 'Gasfitería',
        description: 'Fuga en cocina',
        budget: 45.0,
        district: 'Chiclayo',
        address: 'Av. Balta 123',
        distanceKm: 1.5,
        urgency: 'MEDIA',
        status: JobStatus.searching,
        createdAt: DateTime.now(),
        clientId: 'client-1',
        clientName: 'Ana P.',
        confirmationCode: '1234',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: SendBidScreen(job: job, appState: appState),
        ),
      );
      await tester.pump();

      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('En vivo'), findsNothing);
      expect(find.textContaining('recibes S/ 41.40 (comisión 8%)'), findsOneWidget);
    });
  });
}
