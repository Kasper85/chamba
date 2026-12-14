import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/job_request.dart';
import 'package:chamba/core/utils/phone_launcher.dart';

void main() {
  group('JobRequest phone & V6 launcher', () {
    test('fromJson parses clientPhone and workerPhone when present', () {
      final job = JobRequest.fromJson({
        'id': 'job-1',
        'title': 'Fuga en caño',
        'description': 'Cambio de empaque',
        'category': 'Gasfitería',
        'latitude': -6.77,
        'longitude': -79.84,
        'budget': 80,
        'status': 'ON_THE_WAY',
        'client': {'id': 'c1', 'name': 'Cliente QA', 'phone': '999111222'},
        'worker': {
          'id': 'wp1',
          'user': {'id': 'u2', 'name': 'Técnico QA', 'phone': '988777666'},
        },
      });

      expect(job.clientPhone, '999111222');
      expect(job.workerPhone, '988777666');
    });

    test('launchPhoneDialer returns false for null or empty phone', () async {
      expect(await launchPhoneDialer(null), isFalse);
      expect(await launchPhoneDialer('   '), isFalse);
    });
  });
}
