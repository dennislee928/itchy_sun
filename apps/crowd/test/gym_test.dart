import 'dart:convert';
import 'dart:io';

import 'package:crowd/src/data/places_client.dart';
import 'package:crowd/src/domain/gym.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final fixture = File('test/fixtures/places_gym.json').readAsStringSync();
  const here = LatLng(25.0880, 121.5210);

  test('parsePlaces skips incomplete entries', () {
    final gyms = parsePlaces(jsonDecode(fixture) as Map<String, Object?>);
    expect(gyms.map((g) => g.name), ['臺北市士林運動中心', 'World Gym 士林店', '小樹健身工作室']);
    expect(gyms.first.ratingCount, 5120);
    expect(gyms.last.openNow, isFalse);
  });

  test('distance, public/private, live venue match', () {
    final g = parsePlaces(jsonDecode(fixture) as Map<String, Object?>);
    expect(distanceM(here, g.first.location), closeTo(224, 5));
    expect(g[0].isPublic, isTrue);
    expect(g[1].isPublic, isFalse);
    expect(g[0].liveVenue?.id, 'tpe-shilin');
    expect(g[1].liveVenue, isNull);
    expect(g[0].reportId, 'place:ChIJshilinSportsCenter01');
  });

  group('estimateCrowd', () {
    final g = parsePlaces(jsonDecode(fixture) as Map<String, Object?>);
    final weekdayPeak = DateTime(2026, 11, 30, 19); // Monday 19:00
    final weekdayNight = DateTime(2026, 11, 30, 3);

    test('live beats reports beats model', () {
      final live = estimateCrowd(
        g[0],
        weekdayPeak,
        live: (count: 55, capacity: 100),
        reports: (ratio: 0.9, n: 3),
      );
      expect(live.source, EstimateSource.live);
      expect(live.people, 55);

      final rep = estimateCrowd(g[1], weekdayPeak, reports: (ratio: 0.2, n: 2));
      expect(rep.source, EstimateSource.reports);
      expect(rep.reportCount, 2);
      expect(rep.level, '空');
    });

    test('model follows the hour curve and closed shows zero', () {
      final peak = estimateCrowd(g[1], weekdayPeak);
      final night = estimateCrowd(g[1], weekdayNight);
      expect(peak.source, EstimateSource.model);
      expect(peak.people, greaterThan(night.people));
      expect(peak.level, '擁擠');
      expect(estimateCrowd(g[2], weekdayPeak).source, EstimateSource.closed);
    });

    test('capacity: public fixed, private scales with reviews', () {
      expect(estimateCapacity(g[0]), 120);
      expect(estimateCapacity(g[1]), greaterThan(estimateCapacity(g[2])));
      expect(estimateCapacity(g[2]), inInclusiveRange(20, 250));
    });
  });

  group('PlacesClient', () {
    test(
      'queries each type, merges, filters by radius, sorts by distance',
      () async {
        final bodies = <Map<String, Object?>>[];
        final client = MockClient((r) async {
          expect(r.headers['x-goog-api-key'], 'k');
          expect(r.headers['x-goog-fieldmask'], contains('places.displayName'));
          bodies.add(jsonDecode(r.body) as Map<String, Object?>);
          return http.Response.bytes(utf8.encode(fixture), 200);
        });
        final gyms = await PlacesClient(client, 'k').nearbyGyms(here, 600);
        expect(
          bodies.map((b) => (b['includedTypes']! as List).single),
          PlacesClient.types,
        );
        expect(
          ((bodies.first['locationRestriction']! as Map)['circle']!
              as Map)['radius'],
          600,
        );
        // World Gym is ~880 m away → outside 600 m; duplicates merged.
        expect(gyms.map((g) => g.id), [
          'ChIJclosedStudio000003',
          'ChIJshilinSportsCenter01',
        ]);
      },
    );

    test('surfaces API error message', () async {
      final client = MockClient(
        (_) async => http.Response(
          '{"error":{"code":403,"message":"API key not valid"}}',
          403,
        ),
      );
      expect(
        PlacesClient(client, 'bad').nearbyGyms(here, 1000),
        throwsA(
          isA<PlacesException>()
              .having((e) => e.status, 'status', 403)
              .having((e) => e.message, 'message', 'API key not valid'),
        ),
      );
    });
  });
}
