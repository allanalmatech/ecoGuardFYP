// Pure-logic tests: no device, plugins or network needed.  Run: flutter test
import 'package:eco_guard_app/core/geo/buffer.dart';
import 'package:eco_guard_app/core/i18n/strings.dart';
import 'package:eco_guard_app/domain/models.dart';
import 'package:eco_guard_app/features/auth/auth_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('buffer zone', () {
    // A river running due east along the equator.
    const river = RiverBoundary(points: [[0.0, 30.0], [0.0, 30.01]], bufferM: 100, halfWidthM: 10);

    test('distance matches the server (about 100 m for 0.0009 degrees)', () {
      expect(river.distanceToLine(0.0009, 30.005), closeTo(100.1, 0.5));
    });

    test('inside within 100 m of the water mark, outside beyond it', () {
      expect(river.check(0.0009, 30.005)!.inside, isTrue); // 100 m from line, 90 m from the bank
      expect(river.check(0.0011, 30.005)!.inside, isFalse); // about 112 m from the bank
    });

    test('points past the end of the line measure to the end point', () {
      expect(river.distanceToLine(0.0, 30.011), closeTo(111.2, 1));
    });

    test('no line means no answer, never a false "inside"', () {
      expect(const RiverBoundary(points: []).check(0, 30), isNull);
    });
  });

  group('dictionaries', () {
    test('parses XML and fills placeholders', () {
      final map = Strings.parse('<resources><string name="a">Hello, {name}</string><string name="b"> B &amp; C </string></resources>');
      expect(map, {'a': 'Hello, {name}', 'b': 'B & C'});
    });
  });

  group('contact details', () {
    test('accepts Ugandan phone formats and e-mail', () {
      expect(parseContact('0772 123456')!.phone, '0772123456');
      expect(parseContact('+256772123456')!.phone, '+256772123456');
      expect(parseContact('Kato@Example.org')!.email, 'kato@example.org');
    });

    test('rejects anything else', () {
      expect(parseContact('hello'), isNull);
      expect(parseContact('12345'), isNull);
    });
  });

  group('local report', () {
    LocalReport sample() => LocalReport(id: 'r1', lat: -0.61, lng: 30.65, capturedAt: DateTime.utc(2026, 11, 14, 9), photoPath: '/p.jpg', category: 'construction');

    test('survives a round trip through the database row', () {
      final back = LocalReport.fromRow(sample().toRow());
      expect(back.id, 'r1');
      expect(back.category, 'construction');
      expect(back.syncState, SyncState.queued);
      expect(back.capturedAt.toUtc(), DateTime.utc(2026, 11, 14, 9));
    });

    test('server reply updates status, code and timeline', () {
      final report = sample()
        ..mergeServer({
          'tracking_code': 'RWZ-AB12-XYZ',
          'status': 'accepted',
          'in_buffer': true,
          'points': 25,
          'timeline': [
            {'type': 'submitted', 'note': '', 'at': '2026-11-14T09:00:05Z'},
          ],
        });
      expect(report.trackingCode, 'RWZ-AB12-XYZ');
      expect(report.status, 'accepted');
      expect(report.inBuffer, isTrue);
      expect(report.points, 25);
      expect(report.timeline.single.type, 'submitted');
      expect(report.isOpen, isTrue);
    });

    test('payload never carries the reporter name', () {
      final payload = sample().toPayload('device-1');
      expect(payload.keys, isNot(contains('name')));
      expect(payload['device_id'], 'device-1');
    });
  });
}
