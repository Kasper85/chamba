import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/job_request.dart';
import 'package:chamba/data/models/user_account.dart';
import 'package:chamba/data/services/support_api_service.dart';
import 'package:chamba/presentation/screens/dispute_detail_screen.dart';
import 'package:chamba/presentation/screens/support_screen.dart';
import 'package:chamba/presentation/state/app_state.dart';

class _FakeSupportApiService extends SupportApiService {
  final List<Map<String, dynamic>> disputes;
  final Map<String, dynamic> summary;

  _FakeSupportApiService({
    required this.disputes,
    required this.summary,
  });

  @override
  Future<List<Map<String, dynamic>>> getAllTickets(String token) async => [];

  @override
  Future<List<Map<String, dynamic>>> getAllDisputes(String token) async => disputes;

  @override
  Future<Map<String, dynamic>> getDisputesSummary(String token) async => summary;
}

void main() {
  group('C4 - Panel de Soporte y Resolución con 3 veredictos', () {
    testWidgets('UserAccount.fromJson usa campo isSupport del backend', (tester) async {
      final user = UserAccount.fromJson({
        'id': 'u-sup-email',
        'fullName': 'Soporte Correo',
        'email': 'soporte.correo@chamba.pe',
        'role': 'CLIENT',
        'isSupport': true,
      });
      expect(user.isSupport, isTrue);
    });

    testWidgets('SupportPanelScreen muestra pendientes, badge Vencida (>48h) y abre detalle al tocar', (tester) async {
      final appState = AppState(useMockData: true);
      appState.currentUser = const UserAccount(
        id: 'sup-1',
        fullName: 'Soporte',
        email: 'soporte@chamba.pe',
        role: 'SUPPORT',
        isSupport: true,
      );

      final fakeApi = _FakeSupportApiService(
        summary: {'pendingCount': 2, 'overdueCount': 1},
        disputes: [
          {
            'id': 'disp-overdue',
            'jobRequestId': 'job-1',
            'status': 'ABIERTA',
            'reason': 'Demora en entrega',
            'isOverdue': true,
            'createdAt': DateTime.now().subtract(const Duration(hours: 60)).toIso8601String(),
            'jobRequest': {
              'id': 'job-1',
              'title': 'Instalación eléctrica',
              'budget': 100.0,
              'status': 'EN_DISPUTA',
              'district': 'Chiclayo',
            },
          },
          {
            'id': 'disp-resolved',
            'jobRequestId': 'job-2',
            'status': 'RESUELTA_TRABAJADOR',
            'reason': 'Resuelto',
            'isOverdue': false,
            'createdAt': DateTime.now().subtract(const Duration(hours: 10)).toIso8601String(),
            'jobRequest': {
              'id': 'job-2',
              'title': 'Gasfitería baño',
              'budget': 80.0,
              'status': 'COMPLETADA',
              'district': 'Chiclayo',
            },
          },
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: SupportPanelScreen(appState: appState, supportApi: fakeApi),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('2 pendientes'), findsOneWidget);
      expect(find.text('Vencida'), findsOneWidget);

      await tester.tap(find.text('Instalación eléctrica'));
      await tester.pumpAndSettle();

      expect(find.byType(DisputeDetailScreen), findsOneWidget);
    });

    testWidgets('Soporte ve 3 opciones (Liberar, Reembolsar, Dividir), nota obligatoria y desglose', (tester) async {
      final appState = AppState(useMockData: true);
      appState.currentUser = const UserAccount(
        id: 'sup-1',
        fullName: 'Soporte',
        email: 'soporte@chamba.pe',
        role: 'SUPPORT',
        isSupport: true,
      );

      final job = JobRequest(
        id: 'job-c4-resolve',
        title: 'Reparación de puerta',
        categoryId: 'carpinteria',
        categoryName: 'Carpintería',
        description: 'Puerta desnivelada',
        budget: 100.0,
        district: 'Chiclayo',
        address: 'Av. Grau 100',
        distanceKm: 1.0,
        urgency: 'NORMAL',
        status: JobStatus.inDispute,
        createdAt: DateTime.now(),
        clientId: 'cli-1',
        clientName: 'Ana',
        confirmationCode: '1234',
        workerId: 'wrk-1',
        workerName: 'Luis',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DisputeDetailScreen(appState: appState, job: job),
        ),
      );
      await tester.pumpAndSettle();

      final resolveBtn = find.text('Resolver Disputa (Operador de Soporte)');
      await tester.ensureVisible(resolveBtn);
      await tester.tap(resolveBtn);
      await tester.pumpAndSettle();

      expect(find.text('Liberar al técnico'), findsOneWidget);
      expect(find.text('Reembolsar al cliente'), findsOneWidget);
      expect(find.text('Dividir (1–99%)'), findsOneWidget);
      expect(find.textContaining('al técnico'), findsWidgets);
      expect(find.textContaining('al cliente'), findsWidgets);
      expect(find.textContaining('comisión'), findsWidgets);
    });

    testWidgets('Abre detalle cuando budget y agreedPrice llegan como String (Prisma Decimal)', (tester) async {
      final appState = AppState(useMockData: true);
      appState.currentUser = const UserAccount(
        id: 'sup-1',
        fullName: 'Soporte',
        email: 'soporte@chamba.pe',
        role: 'SUPPORT',
        isSupport: true,
      );

      final fakeApi = _FakeSupportApiService(
        summary: {'pendingCount': 1, 'overdueCount': 0},
        disputes: [
          {
            'id': 'disp-decimal',
            'jobRequestId': 'job-dec',
            'status': 'ABIERTA',
            'reason': 'Prueba de apelación',
            'isOverdue': false,
            'createdAt': DateTime.now().toIso8601String(),
            'jobRequest': {
              'id': 'job-dec',
              'title': 'Prueba de apelación',
              'budget': '20',
              'agreedPrice': '25.50',
              'status': 'EN_DISPUTA',
              'district': 'Chiclayo',
            },
          },
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: SupportPanelScreen(appState: appState, supportApi: fakeApi),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Prueba de apelación').first);
      await tester.pumpAndSettle();

      expect(find.byType(DisputeDetailScreen), findsOneWidget);
    });
  });
}
