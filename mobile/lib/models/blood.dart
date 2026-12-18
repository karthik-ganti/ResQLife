const urgencyLabels = {'normal': 'Normal', 'urgent': 'Urgent', 'critical': 'Critical'};

class Donor {
  Donor({required this.userId, this.available = true, this.lastDonationDate, this.lat, this.lng});

  final String userId;
  bool available;
  DateTime? lastDonationDate;
  double? lat;
  double? lng;

  factory Donor.fromMap(Map<String, dynamic> m) => Donor(
        userId: m['user_id'] as String,
        available: (m['available'] as bool?) ?? true,
        lastDonationDate: m['last_donation_date'] == null ? null : DateTime.parse(m['last_donation_date'] as String),
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
      );
}

class BloodRequest {
  BloodRequest({
    this.id,
    required this.requesterId,
    required this.patientName,
    required this.bloodGroup,
    this.units = 1,
    this.hospitalName,
    required this.lat,
    required this.lng,
    this.urgency = 'urgent',
    this.status = 'open',
    this.neededBy,
    this.createdAt,
  });

  final String? id;
  final String requesterId;
  String patientName;
  String bloodGroup;
  int units;
  String? hospitalName;
  double lat;
  double lng;
  String urgency;
  String status; // open | fulfilled | cancelled
  DateTime? neededBy;
  final DateTime? createdAt;

  factory BloodRequest.fromMap(Map<String, dynamic> m) => BloodRequest(
        id: m['id'] as String,
        requesterId: m['requester_id'] as String,
        patientName: m['patient_name'] as String,
        bloodGroup: m['blood_group'] as String,
        units: (m['units'] as int?) ?? 1,
        hospitalName: m['hospital_name'] as String?,
        lat: (m['lat'] as num).toDouble(),
        lng: (m['lng'] as num).toDouble(),
        urgency: (m['urgency'] as String?) ?? 'normal',
        status: (m['status'] as String?) ?? 'open',
        neededBy: m['needed_by'] == null ? null : DateTime.parse(m['needed_by'] as String).toLocal(),
        createdAt: m['created_at'] == null ? null : DateTime.parse(m['created_at'] as String).toLocal(),
      );

  Map<String, dynamic> toMap() => {
        'requester_id': requesterId,
        'patient_name': patientName.trim(),
        'blood_group': bloodGroup,
        'units': units,
        'hospital_name': (hospitalName ?? '').trim().isEmpty ? null : hospitalName!.trim(),
        'lat': lat,
        'lng': lng,
        'urgency': urgency,
        'status': status,
        'needed_by': neededBy?.toUtc().toIso8601String(),
      };
}

/// A compatible, eligible donor near a request (no personal details until they accept).
class DonorMatch {
  DonorMatch(this.donorId, this.bloodGroup, this.distanceKm);

  final String donorId;
  final String bloodGroup;
  final double distanceKm;

  factory DonorMatch.fromMap(Map<String, dynamic> m) =>
      DonorMatch(m['donor_id'] as String, m['blood_group'] as String, (m['distance_km'] as num).toDouble());
}

class DonorResponse {
  DonorResponse({required this.id, required this.requestId, required this.donorId, required this.status, this.request});

  final String id;
  final String requestId;
  final String donorId;
  final String status; // notified | accepted | declined
  final BloodRequest? request;

  factory DonorResponse.fromMap(Map<String, dynamic> m) => DonorResponse(
        id: m['id'] as String,
        requestId: m['request_id'] as String,
        donorId: m['donor_id'] as String,
        status: m['status'] as String,
        request: m['blood_requests'] == null ? null : BloodRequest.fromMap(m['blood_requests'] as Map<String, dynamic>),
      );
}

class DonorContact {
  DonorContact(this.name, this.phone, this.bloodGroup);

  final String name;
  final String? phone;
  final String? bloodGroup;

  factory DonorContact.fromMap(Map<String, dynamic> m) =>
      DonorContact((m['full_name'] as String?) ?? 'Donor', m['phone'] as String?, m['blood_group'] as String?);
}
