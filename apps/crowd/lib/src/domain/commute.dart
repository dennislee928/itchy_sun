/// A saved trip: walk + optional bus wait/ride + optional YouBike check.
class Trip {
  const Trip({
    required this.id,
    required this.name,
    required this.venueId,
    this.area = '健身房',
    this.walkMinutes = 10,
    this.busCity,
    this.busRoute,
    this.busStop,
    this.busDirection,
    this.rideMinutes = 0,
    this.bikeCity,
    this.bikeStationUid,
    this.threshold = 0.6,
  });

  final String id;
  final String name;
  final String venueId;
  final String area;
  final int walkMinutes;

  /// TDX City code (Taipei, NewTaipei…), route name ("307"), stop name.
  final String? busCity;
  final String? busRoute;
  final String? busStop;
  final int? busDirection;
  final int rideMinutes;
  final String? bikeCity;
  final String? bikeStationUid;
  final double threshold;

  bool get usesBus => busCity != null && busRoute != null && busStop != null;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'venueId': venueId,
    'area': area,
    'walkMinutes': walkMinutes,
    'busCity': busCity,
    'busRoute': busRoute,
    'busStop': busStop,
    'busDirection': busDirection,
    'rideMinutes': rideMinutes,
    'bikeCity': bikeCity,
    'bikeStationUid': bikeStationUid,
    'threshold': threshold,
  };

  factory Trip.fromJson(Map<String, Object?> j) => Trip(
    id: j['id']! as String,
    name: j['name']! as String,
    venueId: j['venueId']! as String,
    area: (j['area'] as String?) ?? '健身房',
    walkMinutes: (j['walkMinutes'] as num?)?.toInt() ?? 10,
    busCity: j['busCity'] as String?,
    busRoute: j['busRoute'] as String?,
    busStop: j['busStop'] as String?,
    busDirection: (j['busDirection'] as num?)?.toInt(),
    rideMinutes: (j['rideMinutes'] as num?)?.toInt() ?? 0,
    bikeCity: j['bikeCity'] as String?,
    bikeStationUid: j['bikeStationUid'] as String?,
    threshold: (j['threshold'] as num?)?.toDouble() ?? 0.6,
  );
}

/// Seconds until the next bus at [stop] from a TDX EstimatedTimeOfArrival
/// response. Null when no bus is running (StopStatus != 0 / no estimate).
int? nextBusSeconds(List<Object?> eta, {required String stop, int? direction}) {
  int? best;
  for (final raw in eta.cast<Map<String, Object?>>()) {
    final name = ((raw['StopName'] as Map?)?['Zh_tw'] as String?) ?? '';
    if (name != stop) continue;
    if (direction != null && raw['Direction'] != direction) continue;
    final est = raw['EstimateTime'];
    if (est is! num || (raw['StopStatus'] ?? 0) != 0) continue;
    if (best == null || est < best) best = est.toInt();
  }
  return best;
}

/// Rentable bikes at a YouBike station from a TDX Bike/Availability response.
int? bikesAvailable(List<Object?> availability, String stationUid) {
  for (final raw in availability.cast<Map<String, Object?>>()) {
    if (raw['StationUID'] == stationUid) {
      return (raw['AvailableRentBikes'] as num?)?.toInt();
    }
  }
  return null;
}

/// Total door-to-door minutes; bus wait counts when the trip uses a bus.
int commuteMinutes(Trip t, {int? busWaitSeconds}) =>
    t.walkMinutes +
    t.rideMinutes +
    (t.usesBus && busWaitSeconds != null ? (busWaitSeconds / 60).ceil() : 0);
