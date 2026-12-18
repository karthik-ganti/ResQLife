const ambulanceStatusLabels = {
  'requested': 'Looking for an ambulance',
  'accepted': 'Ambulance assigned',
  'en_route': 'On the way',
  'arrived': 'Arrived',
  'completed': 'Completed',
  'cancelled': 'Cancelled',
};

/// The order a driver moves a job through.
const nextDriverStatus = {'accepted': 'en_route', 'en_route': 'arrived', 'arrived': 'completed'};

class Ambulance {
  Ambulance({
    this.id,
    required this.driverId,
    required this.vehicleNumber,
    this.type = 'basic',
    this.status = 'offline',
    this.lat,
    this.lng,
    this.verified = false,
  });

  final String? id;
  final String driverId;
  String vehicleNumber;
  String type; // basic | advanced
  String status; // offline | available | busy
  double? lat;
  double? lng;
  final bool verified;

  factory Ambulance.fromMap(Map<String, dynamic> m) => Ambulance(
        id: m['id'] as String,
        driverId: m['driver_id'] as String,
        vehicleNumber: m['vehicle_number'] as String,
        type: (m['ambulance_type'] as String?) ?? 'basic',
        status: (m['status'] as String?) ?? 'offline',
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
        verified: (m['verified'] as bool?) ?? false,
      );
}

class NearbyAmbulance {
  NearbyAmbulance(this.id, this.vehicleNumber, this.type, this.distanceKm, this.lat, this.lng);

  final String id;
  final String vehicleNumber;
  final String type;
  final double distanceKm;
  final double lat;
  final double lng;

  factory NearbyAmbulance.fromMap(Map<String, dynamic> m) => NearbyAmbulance(
        m['ambulance_id'] as String,
        m['vehicle_number'] as String,
        m['ambulance_type'] as String,
        (m['distance_km'] as num).toDouble(),
        (m['lat'] as num).toDouble(),
        (m['lng'] as num).toDouble(),
      );
}

class AmbulanceRequest {
  AmbulanceRequest({
    required this.id,
    required this.requesterId,
    this.ambulanceId,
    required this.lat,
    required this.lng,
    this.address,
    this.notes,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String requesterId;
  final String? ambulanceId;
  final double lat;
  final double lng;
  final String? address;
  final String? notes;
  final String status;
  final DateTime createdAt;

  bool get active => status != 'completed' && status != 'cancelled';

  factory AmbulanceRequest.fromMap(Map<String, dynamic> m) => AmbulanceRequest(
        id: m['id'] as String,
        requesterId: m['requester_id'] as String,
        ambulanceId: m['ambulance_id'] as String?,
        lat: (m['lat'] as num).toDouble(),
        lng: (m['lng'] as num).toDouble(),
        address: m['pickup_address'] as String?,
        notes: m['notes'] as String?,
        status: m['status'] as String,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      );
}

class PersonContact {
  PersonContact(this.name, this.phone, [this.vehicleNumber]);

  final String name;
  final String? phone;
  final String? vehicleNumber;
}
