import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chamba/data/mock/mock_data.dart';
import 'package:chamba/data/models/job_request.dart';
import 'package:chamba/presentation/screens/client_job_tracking_view.dart';
import 'package:chamba/presentation/state/app_state.dart';
import 'package:chamba/presentation/widgets/evidence_photo_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestHttpOverrides extends HttpOverrides {
  bool shouldFail;
  int requestCount = 0;

  _TestHttpOverrides({this.shouldFail = false});

  // 1x1 transparent PNG
  static final List<int> _pngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  );

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _MockHttpClient(this);
  }
}

class _MockHttpClient implements HttpClient {
  final _TestHttpOverrides overrides;
  _MockHttpClient(this.overrides);

  @override
  bool autoUncompress = true;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    overrides.requestCount++;
    return _MockHttpClientRequest(overrides.shouldFail);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientRequest implements HttpClientRequest {
  final bool shouldFail;
  _MockHttpClientRequest(this.shouldFail);

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  int contentLength = -1;

  @override
  final HttpHeaders headers = _MockHttpHeaders();

  @override
  Future<HttpClientResponse> close() async => _MockHttpClientResponse(shouldFail);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientResponse extends Stream<List<int>> implements HttpClientResponse {
  final bool shouldFail;
  _MockHttpClientResponse(this.shouldFail);

  @override
  int get statusCode => shouldFail ? 403 : 200;

  @override
  int get contentLength => shouldFail ? 0 : _TestHttpOverrides._pngBytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final stream = shouldFail
        ? Stream<List<int>>.empty()
        : Stream<List<int>>.fromIterable([_TestHttpOverrides._pngBytes]);
    return stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  Future<E> drain<E>([E? futureValue]) => Future<E>.value(futureValue as E);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  final httpOverrides = _TestHttpOverrides(shouldFail: false);

  setUpAll(() {
    HttpOverrides.global = httpOverrides;
  });

  tearDownAll(() {
    HttpOverrides.global = null;
  });

  testWidgets('EvidencePhotoPreview: foto cargada se puede tocar para abrir en grande', (tester) async {
    httpOverrides.shouldFail = false;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: EvidencePhotoPreview(
            url: 'https://signed.r2.test/evidence/before.jpg?X-Amz-Signature=ok',
            height: 90,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('No se pudo cargar'), findsNothing);

    // Tocar la foto la abre en grande con InteractiveViewer
    await tester.tap(find.byType(EvidencePhotoPreview));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('EvidencePhotoPreview: error muestra "No se pudo cargar" con botón Reintentar', (tester) async {
    httpOverrides.shouldFail = true;
    int retryCallbacks = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EvidencePhotoPreview(
            url: 'https://signed.r2.test/evidence/broken.jpg?X-Amz-Signature=bad',
            height: 90,
            onRetry: () async {
              retryCallbacks++;
            },
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo cargar'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);

    final initialRequests = httpOverrides.requestCount;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(retryCallbacks, 1);
    expect(httpOverrides.requestCount, greaterThan(initialRequests));
  });

  testWidgets('ClientJobTrackingView: sin foto muestra 0 / 2 Fotos y placeholders y soporta RefreshIndicator', (tester) async {
    final appState = AppState(useMockData: true);
    final baseJob = MockData.initialJobs.first.copyWith(
      status: JobStatus.inProgress,
      isPinVerified: true,
      beforePhotoTag: null,
      afterPhotoTag: null,
    );

    // Asegurar que beforePhotoTag y afterPhotoTag estén nulos
    final jobWithoutPhotos = JobRequest(
      id: baseJob.id,
      title: baseJob.title,
      categoryId: baseJob.categoryId,
      categoryName: baseJob.categoryName,
      description: baseJob.description,
      budget: baseJob.budget,
      status: JobStatus.inProgress,
      district: baseJob.district,
      address: baseJob.address,
      distanceKm: baseJob.distanceKm,
      urgency: baseJob.urgency,
      latitude: baseJob.latitude,
      longitude: baseJob.longitude,
      createdAt: baseJob.createdAt,
      clientId: baseJob.clientId,
      clientName: baseJob.clientName,
      confirmationCode: baseJob.confirmationCode,
      workerId: baseJob.workerId,
      workerName: baseJob.workerName,
      isPinVerified: true,
      beforePhotoTag: null,
      afterPhotoTag: null,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ClientJobTrackingView(
          appState: appState,
          job: jobWithoutPhotos,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('0 / 2 Fotos'), findsOneWidget);
    expect(find.text('A la espera de foto inicial del técnico'), findsOneWidget);
    expect(find.text('Se cargará al concluir la labor'), findsOneWidget);
    expect(find.byType(RefreshIndicator), findsOneWidget);
  });
}
