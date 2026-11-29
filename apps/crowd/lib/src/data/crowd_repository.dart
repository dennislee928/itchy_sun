import 'dart:convert';

import 'package:core_storage/core_storage.dart';
import 'package:http/http.dart' as http;

import '../domain/baseline.dart';
import '../domain/commute.dart';
import '../domain/decision.dart';
import '../domain/occupancy.dart';
import '../domain/venues.dart';

enum DataSource { proxy, direct, none }

class VenueSnapshot {
  const VenueSnapshot({
    required this.venue,
    required this.source,
    this.areas = const [],
    this.at,
    this.forecast = const {},
    this.reportRatio,
    this.reportCount = 0,
  });

  final Venue venue;
  final DataSource source;
  final List<AreaCount> areas;
  final DateTime? at;

  /// Hourly expected ratio per area, index 0 = current hour.
  final Map<String, List<double?>> forecast;
  final double? reportRatio;
  final int reportCount;

  AreaCount? area(String name) =>
      areas.where((a) => a.area == name).firstOrNull;

  /// Live ratio, falling back to crowd reports.
  double? liveRatio(String area) => this.area(area)?.ratio ?? reportRatio;
}

class TripStatus {
  const TripStatus({
    required this.trip,
    required this.decision,
    required this.commuteMinutes,
    this.busWaitSeconds,
    this.bikes,
  });
  final Trip trip;
  final Decision decision;
  final int commuteMinutes;
  final int? busWaitSeconds;
  final int? bikes;
}

class CrowdRepository {
  CrowdRepository({
    required this.store,
    required this.client,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const settings = 'settings';
  static const trips = 'trips';
  static const baselines = 'baselines';
  static const sampleEvery = Duration(minutes: 10);
  static const userAgent = 'itch-crowd/0.1';

  final DocumentStore store;
  final http.Client client;
  final DateTime Function() _clock;

  // --- settings & trips ---
  Future<String?> proxyUrl() async {
    final u = (await store.get(settings, 'proxy'))?.data['url'] as String?;
    return (u == null || u.trim().isEmpty)
        ? null
        : u.trim().replaceAll(RegExp(r'/+$'), '');
  }

  Future<void> setProxyUrl(String? url) =>
      store.put(settings, 'proxy', {'url': url});

  /// Build-time key (`--dart-define=GOOGLE_PLACES_KEY=…`), overridable in
  /// settings.
  static const bundledPlacesKey = String.fromEnvironment('GOOGLE_PLACES_KEY');

  Future<String?> placesKey() async {
    final k = (await store.get(settings, 'places'))?.data['key'] as String?;
    if (k != null && k.trim().isNotEmpty) return k.trim();
    return bundledPlacesKey.isEmpty ? null : bundledPlacesKey;
  }

  Future<void> setPlacesKey(String? key) =>
      store.put(settings, 'places', {'key': key});

  Future<double> radiusKm() async =>
      ((await store.get(settings, 'radius'))?.data['km'] as num?)?.toDouble() ??
      2;

  Future<void> setRadiusKm(double km) =>
      store.put(settings, 'radius', {'km': km});

  /// Crowd-report estimates for many ids at once. Needs the proxy.
  Future<Map<String, ({double ratio, int n})>> reportsFor(
    Iterable<String> ids,
  ) async {
    final proxy = await proxyUrl();
    if (proxy == null || ids.isEmpty) return const {};
    try {
      final res = await client
          .get(
            Uri.parse('$proxy/reports')
                .replace(queryParameters: {'ids': ids.take(60).join(',')}),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return const {};
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, Object?>;
      return {
        for (final e
            in ((j['reports'] as Map?) ?? const {})
                .cast<String, Object?>()
                .entries)
          e.key: (
            ratio: ((e.value! as Map)['ratio']! as num).toDouble(),
            n: ((e.value! as Map)['n']! as num).toInt(),
          ),
      };
    } on Object {
      return const {};
    }
  }

  Future<List<Trip>> listTrips() async => [
    for (final d in await store.list(trips)) Trip.fromJson(d.data),
  ];
  Stream<List<Trip>> watchTrips() =>
      store.watch(trips).map((l) => [for (final d in l) Trip.fromJson(d.data)]);
  Future<void> saveTrip(Trip t) => store.put(trips, t.id, t.toJson());
  Future<void> deleteTrip(Trip t) => store.delete(trips, t.id);

  // --- venues ---
  Future<List<VenueSnapshot>> snapshots() async {
    final proxy = await proxyUrl();
    final now = _clock();
    if (proxy != null) {
      try {
        final res = await client.get(Uri.parse('$proxy/venues'));
        if (res.statusCode == 200) {
          final list = await _fromProxy(
            jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, Object?>,
          );
          await _sample(list, now);
          return list;
        }
      } on Object {
        // fall through to direct mode
      }
    }
    final list = await Future.wait(venues.map((v) => _direct(v, now)));
    await _sample(list, now);
    return list;
  }

  Future<List<VenueSnapshot>> _fromProxy(Map<String, Object?> j) async {
    final out = <VenueSnapshot>[];
    for (final raw in (j['venues']! as List).cast<Map<String, Object?>>()) {
      final v = venueById(raw['id']! as String);
      if (v == null) continue;
      final live = raw['live'] as Map<String, Object?>?;
      final rep = raw['reports'] as Map<String, Object?>?;
      final fc = (raw['forecast'] as Map<String, Object?>?) ?? const {};
      var forecast = {
        for (final e in fc.entries)
          e.key: [for (final x in e.value! as List) (x as num?)?.toDouble()],
      };
      if (forecast.isEmpty) forecast = await _localForecast(v);
      out.add(
        VenueSnapshot(
          venue: v,
          source: DataSource.proxy,
          areas: [
            for (final a
                in ((live?['areas'] as List?) ?? const [])
                    .cast<Map<String, Object?>>())
              AreaCount.fromJson(a),
          ],
          at: live == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(
                  (live['at']! as num).toInt(),
                ),
          forecast: forecast,
          reportRatio: (rep?['ratio'] as num?)?.toDouble(),
          reportCount: (rep?['n'] as num?)?.toInt() ?? 0,
        ),
      );
    }
    return out;
  }

  Future<VenueSnapshot> _direct(Venue v, DateTime now) async {
    final forecast = await _localForecast(v);
    if (!v.scrapable) {
      return VenueSnapshot(
        venue: v,
        source: DataSource.none,
        forecast: forecast,
      );
    }
    try {
      final res = await client
          .get(Uri.parse(v.url), headers: {'user-agent': userAgent})
          .timeout(const Duration(seconds: 10));
      final areas = res.statusCode == 200
          ? parseOccupancy(utf8.decode(res.bodyBytes, allowMalformed: true))
          : const <AreaCount>[];
      return VenueSnapshot(
        venue: v,
        source: areas.isEmpty ? DataSource.none : DataSource.direct,
        areas: areas,
        at: areas.isEmpty ? null : now,
        forecast: forecast,
      );
    } on Object {
      return VenueSnapshot(
        venue: v,
        source: DataSource.none,
        forecast: forecast,
      );
    }
  }

  Future<Map<String, List<double?>>> _localForecast(Venue v) async {
    final d = await store.get(baselines, v.id);
    if (d == null) return const {};
    final now = _clock();
    return {
      for (final e in (d.data['areas']! as Map).cast<String, Object?>().entries)
        e.key: Baseline.fromJson((e.value! as Map).cast<String, Object?>())
            .forecast(now, 12),
    };
  }

  /// Local baseline: at most one sample per venue per [sampleEvery].
  Future<void> _sample(List<VenueSnapshot> list, DateTime now) async {
    for (final s in list) {
      if (s.areas.isEmpty) continue;
      final d = await store.get(baselines, s.venue.id);
      final last = d?.data['last'] as int?;
      if (last != null &&
          now.millisecondsSinceEpoch - last < sampleEvery.inMilliseconds) {
        continue;
      }
      final areas = ((d?.data['areas'] as Map?) ?? const {})
          .cast<String, Object?>();
      final next = <String, Object?>{...areas};
      for (final a in s.areas) {
        final b = areas[a.area] == null
            ? Baseline()
            : Baseline.fromJson(
                (areas[a.area]! as Map).cast<String, Object?>(),
              );
        next[a.area] = b.add(now, a.ratio).toJson();
      }
      await store.put(baselines, s.venue.id, {
        'last': now.millisecondsSinceEpoch,
        'areas': next,
      });
    }
  }

  /// Sends a 1-tap crowd report. Needs the proxy.
  Future<bool> report(String venueId, String level) async {
    final proxy = await proxyUrl();
    if (proxy == null) return false;
    final res = await client.post(
      Uri.parse('$proxy/reports'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'venue': venueId, 'level': level}),
    );
    return res.statusCode == 201;
  }

  // --- trips ---
  Future<TripStatus> status(Trip t, VenueSnapshot? s) async {
    final proxy = await proxyUrl();
    int? busWait;
    int? bikes;
    if (proxy != null && t.usesBus) {
      busWait = await _tdxList(
        '$proxy/tdx/v2/Bus/EstimatedTimeOfArrival/City/${t.busCity}/${Uri.encodeComponent(t.busRoute!)}',
        (l) => nextBusSeconds(l, stop: t.busStop!, direction: t.busDirection),
      );
    }
    if (proxy != null && t.bikeCity != null && t.bikeStationUid != null) {
      bikes = await _tdxList(
        '$proxy/tdx/v2/Bike/Availability/City/${t.bikeCity}',
        (l) => bikesAvailable(l, t.bikeStationUid!),
      );
    }
    final minutes = commuteMinutes(t, busWaitSeconds: busWait);
    final d = decide(
      now: _clock(),
      liveRatio: s?.liveRatio(t.area),
      forecast: s?.forecast[t.area] ?? const [],
      commuteMinutes: minutes,
      threshold: t.threshold,
    );
    return TripStatus(
      trip: t,
      decision: d,
      commuteMinutes: minutes,
      busWaitSeconds: busWait,
      bikes: bikes,
    );
  }

  Future<int?> _tdxList(String url, int? Function(List<Object?>) pick) async {
    try {
      final res = await client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      return pick(jsonDecode(utf8.decode(res.bodyBytes)) as List<Object?>);
    } on Object {
      return null;
    }
  }
}
